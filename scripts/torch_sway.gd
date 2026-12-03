extends Reference
## The goggles' torch is strapped to your head, not welded to your eyes. It has weight: it
## lags when you turn and swings past when you stop, it jolts down on every footfall and leans
## left / right with the stride, it dips when you land, it drifts with your breathing, it
## shakes when you are scared. A damped spring (camera-relative yaw / pitch of the beam)
## driven by all of that. Godot 3.

const OMEGA = 13.0            # spring stiffness (rad/s): how fast the beam catches up
const ZETA = 0.42             # damping < 1: it swings past a little, then settles
const DRAG = 0.62             # how much of a head turn the beam does not follow at once
const MAX_YAW = deg2rad(9.0)    # soft limits: the strap stretches, then holds
const MAX_PITCH = deg2rad(7.0)
const AIM_DOWN = deg2rad(1.2) # head torches point a hair below the eye line
const EMIT = Vector3(0.045, 0.035, -0.07)   # the lamp sits on the goggles, up and to the right

var off = Vector2.ZERO        # beam offset from the view: x yaw (+ right), y pitch (+ up), rad
var vel = Vector2.ZERO
var bob = Vector2.ZERO        # the gait itself, laid on top of the spring (too fast for it)
var _prev_fwd = Vector3.ZERO
var _last_step = 0
var _prev_land_v = 0.0
var _t = 0.0
var _breath = 0.0             # breathing phase (it speeds up when you are scared)
var _sway = 0.0
var _noise = OpenSimplexNoise.new()
var _rng = RandomNumberGenerator.new()


func _init() -> void:
	_noise.period = 1.0
	_noise.octaves = 2
	_rng.randomize()


func reset() -> void:
	off = Vector2.ZERO
	vel = Vector2.ZERO
	bob = Vector2.ZERO
	_prev_fwd = Vector3.ZERO


## One frame. basis: the camera's global basis. p: the player whose head it is (or null when
## you are spectating: then the beam only lags). fear 0..1 (world.danger): you breathe fast,
## your head shakes. Read dir_local() / local_transform() after.
func step(delta: float, basis: Basis, p, fear := 0.0) -> void:
	if delta <= 0.0:
		return
	_t += delta
	var fwd = -basis.z
	# the head turned: the lamp's weight keeps part of it pointing where it was
	if _prev_fwd != Vector3.ZERO:
		var lf = basis.xform_inv(_prev_fwd)
		var dyaw = atan2(lf.x, -lf.z)
		var dpitch = atan2(lf.y, Vector2(lf.x, lf.z).length())
		if abs(dyaw) > 0.6 or abs(dpitch) > 0.6:      # a cut (teleport, respawn, the scare)
			reset()
		else:
			off += Vector2(dyaw, dpitch) * DRAG
	_prev_fwd = fwd
	var target = Vector2(0.0, -AIM_DOWN)
	var k = 0.0
	var bob_to = Vector2.ZERO
	if p != null:
		k = clamp(p._bob_amp, 0.0, 1.3)
		var crouch = p.crouching
		var ck = k * (0.5 if crouch else 1.0)
		# the gait: each footfall drops the lamp and it bounces back up before the next one; the
		# stride swings it toward the foot you are on, tracing a loose figure eight
		var u = fposmod(p._phase, PI) / PI
		var fall = 6.0 * u * exp(1.0 - 6.0 * u) - 6.0 * exp(-5.0) * u
		bob_to.y = -fall * deg2rad(1.5) * ck
		bob_to.x = sin(p._phase) * deg2rad(1.5) * ck + sin(2.0 * p._phase) * deg2rad(0.35) * ck
		# a footfall: the strap gives, the beam drops and kicks sideways
		var idx = int(floor(p._phase / PI))
		if idx != _last_step:
			_last_step = idx
			if p.is_on_floor() and k > 0.15:
				var s = k * (0.55 if crouch else 1.0)
				var side = 1.0 if idx % 2 == 0 else -1.0
				vel.y -= deg2rad(26.0) * s * _rng.randf_range(0.8, 1.2)
				vel.x += deg2rad(10.0) * s * (side * 0.6 + _rng.randf_range(-0.5, 0.5))
		# landing from a fall or a jump: a hard dip
		var lv = p._land_v
		if lv < _prev_land_v - 0.25:
			vel.y += (lv - _prev_land_v) * deg2rad(55.0)
			vel.x += _rng.randf_range(-1.0, 1.0) * deg2rad(10.0)
		_prev_land_v = lv
		# trauma (a scream next to you, a hit): the lamp rattles
		var sh = p.trauma * p.trauma
		bob_to += Vector2(_noise.get_noise_2d(_t * 22.0, 3.0), _noise.get_noise_2d(7.0, _t * 22.0)) * deg2rad(3.0) * sh
	# breathing: a slow rise and fall, a slower drift sideways (strongest when you stand still);
	# scared, it turns to panting
	fear = clamp(fear, 0.0, 1.0)
	_breath += delta * (1.35 + fear * 3.2)
	_sway += delta * (0.61 + fear * 0.9)
	var still = 1.0 - clamp(k, 0.0, 1.0) * 0.6
	target.y += sin(_breath) * deg2rad(0.45 + fear * 0.35) * still
	target.x += sin(_sway + 1.3) * deg2rad(0.3) * still
	# the tremor of a body in the dark: tiny, quick, never zero; when he is close, a shake
	# (straight on the beam: it is the head itself, the spring would smooth it away)
	var tr = deg2rad(0.25 + fear * fear * 2.0)
	var tf = 5.0 + fear * 7.0
	bob_to += Vector2(_noise.get_noise_2d(_t * tf, 11.0), _noise.get_noise_2d(19.0, _t * tf) * 0.8) * tr
	bob = bob.linear_interpolate(bob_to, 1.0 - exp(-delta * 35.0))
	# integrate the spring in small steps (stable at any frame rate)
	var n = int(ceil(delta / (1.0 / 240.0)))
	var h = delta / n
	for i in n:
		var acc = (target - off) * OMEGA * OMEGA - vel * 2.0 * ZETA * OMEGA
		vel += acc * h
		off += vel * h
	# far past the soft limit the strap is taut: no further
	if abs(off.x) > MAX_YAW * 1.8:
		off.x = sign(off.x) * MAX_YAW * 1.8
		vel.x = min(vel.x * sign(off.x), 0.0) * sign(off.x)
	if abs(off.y) > MAX_PITCH * 1.8:
		off.y = sign(off.y) * MAX_PITCH * 1.8
		vel.y = min(vel.y * sign(off.y), 0.0) * sign(off.y)


## The offset as seen: it eases into the limits instead of hitting a wall.
func shown() -> Vector2:
	var o = off + bob
	return Vector2(MAX_YAW * _soft(o.x / MAX_YAW), MAX_PITCH * _soft(o.y / MAX_PITCH))


static func _soft(x: float) -> float:
	# tanh: linear near zero, flattens toward 1
	var e = exp(2.0 * clamp(x, -6.0, 6.0))
	return (e - 1.0) / (e + 1.0)


## The beam's direction in camera space.
func dir_local() -> Vector3:
	var o = shown()
	return Vector3(sin(o.x) * cos(o.y), sin(o.y), -cos(o.x) * cos(o.y))


## The lamp's place and aim in camera space (for the SpotLight that is a child of the camera).
func local_transform() -> Transform:
	return Transform(Basis(), EMIT).looking_at(EMIT + dir_local(), Vector3.UP)
