extends CanvasLayer
## THE END. After jupiter: back on earth, 3 am, in the office where it started. The feed says
## you're home; for the first time since the descent the goggles come off. At the end of the
## hall, pinned to the wall: the crew's photo and mateo's notes ("earth: under an office").
## The lights go out behind you, one by one. Far away, three knocks on wood. Then the credits.
## The hall is built inside the game's world (far below the run) and seen through the game's own
## goggles filter, which fades out when they come off. The ending itself sits on the tree's
## root, so if a multiplayer round ends under it, the credits keep rolling over the lobby.
## Esc / B / start / "skip" ends it.

signal finished

const L := 16.0           # the hall (m)
const W := 2.6
const H := 2.75
const MUSIC := "mateo_theme"
const CARD := "he will call again tomorrow, at 3 am."
const LINES = [
	# [when, who, text, seconds on screen]
	[1.6, "hush", "operative 03. the feed has you. you're back on earth.", 4.2],
	[6.2, "hush", "kaseoh stayed on jupiter, holding the door. the others never left.", 4.0],
	[10.9, "", "for the first time since the descent, the goggles come off.", 3.6],
	[15.0, "", "the crew. all five of them. 2011.", 3.0],
	[18.6, "", "mateo's notes. the keys are a map.", 3.0],
	[21.8, "", "earth: under an office. a door that answers when you shout.", 3.8],
	[26.7, "", "tung  tung  tung …", 1.6],
	[28.1, "", "…  sahur      (1/3)", 1.6],
]
# where the camera is and what it looks at, over time
const PATH = [
	[0.0, Vector3(0.0, 1.62, 0.4), Vector3(0.0, 1.55, -10.0)],
	[10.5, Vector3(0.0, 1.62, -9.2), Vector3(0.0, 1.5, -16.0)],
	[14.0, Vector3(0.05, 1.6, -13.0), Vector3(-0.42, 1.52, -16.0)],
	[17.0, Vector3(-0.22, 1.58, -14.7), Vector3(-0.42, 1.52, -16.0)],
	[19.5, Vector3(0.25, 1.5, -15.0), Vector3(0.4, 1.47, -16.0)],
	[22.4, Vector3(0.32, 1.42, -15.38), Vector3(0.31, 1.37, -16.0)],
	[26.3, Vector3(0.32, 1.42, -15.5), Vector3(0.31, 1.37, -16.0)],
	[29.6, Vector3(0.15, 1.55, -15.1), Vector3(-2.2, 1.6, -9.0)],
]
const CREDITS = [
	["sahur", "title"],
	["", "gap"],
	["created by", "role"],
	["epikdata", "name"],
	["", "gap"],
	["programming", "role"],
	["epikdata", "name"],
	["", "gap"],
	["art", "role"],
	["yink64", "name"],
	["", "gap"],
	["made with", "role"],
	["godot engine", "small"],
	["", "gap"],
	["fonts", "role"],
	["inter · rasmus andersson", "small"],
	["nothing you could do · kimberly geswein", "small"],
	["", "gap"],
	["voices", "role"],
	["kokoro-82m", "small"],
	["", "gap2"],
	["sector 4 is a fan parody of the \"2011 jupiter incident\" meme.", "note"],
	["all characters are fictional: any resemblance to real people is parody.", "note"],
	["", "gap2"],
	["thank you for playing.", "end"],
]
const HALL_AT := Vector3(0, -2400, 0)   # far under the run: nothing else is down here

var _t := 0.0
var _phase := "epilogue"      # epilogue -> credits -> out
var _done := false
var _fired := {}
var _world: Spatial            # the game's world (null or freed: no hall, straight to the card)
var _hall: Spatial
var _cam: Camera
var _env: Environment
var _old_env: Environment
var _hidden := []             # what was switched off for the hall: [node, property]
var _post_base := 1.0
var _lamps := []              # [OmniLight, panel material]
var _hud: Control
var _timecode: Label
var _sub: Label
var _sub_box: PanelContainer
var _sub_t := 0.0
var _black: ColorRect
var _card: Label
var _credits_root: Control
var _credits: VBoxContainer
var _end_line: Label
var _hold := 0.0
var _skip: Button
var _players := {}
var _mouse_before := 0
var _muted := []


func setup(world: Spatial) -> void:
	_world = world


func _ready() -> void:
	layer = 120
	pause_mode = Node.PAUSE_MODE_PROCESS
	_mouse_before = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_setup_audio()
	if _world and is_instance_valid(_world) and not _world.headless:
		_build_hall()
	else:
		_t = 29.5                 # nothing to see it in: straight to the card and the credits
	_build_ui()
	if _hall:
		_loop("fridge_hum", -15.0)
		_loop("nv_hum", -22.0)


# ------------------------------------------------------------------ sound
## Its own bus; the game's (the world, or the lobby that loads under it) stay quiet meanwhile.
func _setup_audio() -> void:
	if AudioServer.get_bus_index("Ending") == -1:
		AudioServer.add_bus()
		var i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Ending")
		AudioServer.set_bus_send(i, "Master")
		var rv = AudioEffectReverb.new()
		rv.room_size = 0.8
		rv.damping = 0.4
		rv.wet = 0.18
		rv.dry = 1.0
		rv.predelay_msec = 30
		AudioServer.add_bus_effect(i, rv)
	_quiet_game(true)


func _quiet_game(on: bool) -> void:
	for b in ["SFX", "Amb"]:
		var i = AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_mute(i, on)
	if on:
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), false)


func _player(sname: String, vol_db: float, pitch := 1.0) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.stream = Audio.get_stream(sname)
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.bus = "Ending"
	p.pause_mode = Node.PAUSE_MODE_PROCESS
	add_child(p)
	return p


func _play(sname: String, vol_db := 0.0, pitch := 1.0) -> void:
	var p = _player(sname, vol_db, pitch)
	p.play()
	p.connect("finished", p, "queue_free")


func _loop(sname: String, vol_db: float) -> void:
	# the game's own sample, started again whenever it ends (a hum: the seam doesn't show)
	var p = _player(sname, vol_db)
	p.connect("finished", p, "play")
	p.play()
	_players[sname] = p


func _fade_out(sname: String, dur: float) -> void:
	var p: AudioStreamPlayer = _players.get(sname)
	if p == null or not is_instance_valid(p):
		return
	_players.erase(sname)
	var tw = create_tween()
	tw.tween_property(p, "volume_db", -60.0, dur)
	tw.tween_callback(p, "queue_free")


# ------------------------------------------------------------------ the hall
func _build_hall() -> void:
	_hall = Spatial.new()
	_hall.name = "TheEnd"
	_hall.translation = HALL_AT
	_world.add_child(_hall)
	var root = _hall
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0, 0, 0)
	_env.ambient_light_color = Color(0.92, 0.88, 0.62)
	_env.ambient_light_energy = 0.3
	_env.fog_enabled = true
	_env.fog_color = Color(0.3, 0.29, 0.2)
	_env.fog_depth_begin = 5.0
	_env.fog_depth_end = 24.0
	var w3d = _world.get_world()
	_old_env = w3d.environment
	w3d.environment = _env
	# the run's suns would shine straight through the hall's ceiling
	for n in _all(_world):
		if n is DirectionalLight and n.visible:
			n.visible = false
			_hidden.append([n, "visible"])
	# every interface layer of the run out of sight, except the goggles' filter (it is the
	# picture now). Moved off screen rather than hidden, so nothing the run still shows (a radio
	# line, the boss's tape overlay) can come back over the hall; checked again while it plays.
	if _world.post:
		_post_base = float(_world.post.get_shader_param("intensity"))
		_world.post.set_shader_param("vhs", 0.0)
	_hide_layers()
	var wall = _mat("res://textures/wallpaper.png", 0.8, Color(1.0, 0.96, 0.78))
	var carpet = _mat("res://textures/carpet.png", 0.6, Color(0.85, 0.8, 0.62))
	var ceil_m = _mat("res://textures/ceiling.png", 0.8, Color(0.9, 0.9, 0.86))
	_box(root, Vector3(W, 0.1, L + 3.0), Vector3(0, -0.05, -L / 2 + 0.5), carpet)
	_box(root, Vector3(W, 0.1, L + 3.0), Vector3(0, H + 0.05, -L / 2 + 0.5), ceil_m)
	_box(root, Vector3(0.2, H, L + 3.0), Vector3(-W / 2 - 0.1, H / 2, -L / 2 + 0.5), wall)
	_box(root, Vector3(0.2, H, L + 3.0), Vector3(W / 2 + 0.1, H / 2, -L / 2 + 0.5), wall)
	_box(root, Vector3(W + 0.4, H, 0.2), Vector3(0, H / 2, -L - 0.1), wall)
	_box(root, Vector3(W + 0.4, H, 0.2), Vector3(0, H / 2, 2.0), wall)
	var base = SpatialMaterial.new()
	base.albedo_color = Color(0.42, 0.36, 0.2)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.04, 0.12, L + 3.0), Vector3(sx * (W / 2 - 0.02), 0.06, -L / 2 + 0.5), base)
	# the drop-ceiling lamps, four of them, warm
	for k in 4:
		var z = -2.0 - k * 4.0
		var pm = SpatialMaterial.new()
		pm.flags_unshaded = true
		pm.albedo_color = Color(1.0, 0.97, 0.86)
		var q = QuadMesh.new()
		q.size = Vector2(0.6, 0.6)
		var panel = MeshInstance.new()
		panel.mesh = q
		panel.material_override = pm
		panel.translation = Vector3(0, H - 0.005, z)
		panel.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(panel)
		var l = OmniLight.new()
		l.translation = Vector3(0, H - 0.35, z)
		l.light_color = Color(1.0, 0.93, 0.78)
		l.light_energy = 1.15
		l.omni_range = 6.0
		l.omni_attenuation = 1.4
		root.add_child(l)
		_lamps.append([l, pm])
	# the board at the end: cork, the crew's photo, mateo's notes, red pins
	var cork = SpatialMaterial.new()
	cork.albedo_color = Color(0.46, 0.33, 0.2)
	cork.roughness = 1.0
	_box(root, Vector3(1.7, 1.05, 0.04), Vector3(0, 1.5, -L + 0.02), cork)
	_pinned(root, "res://textures/crew_photo.png", Vector2(0.4, 0.47), Vector3(-0.42, 1.52, -L + 0.05), 3.0)
	_pinned(root, "res://textures/mateo_notes.png", Vector2(0.78, 0.52), Vector3(0.4, 1.47, -L + 0.055), -2.0)
	_cam = Camera.new()
	_cam.fov = 62.0
	_cam.near = 0.05
	_cam.far = 60.0
	root.add_child(_cam)
	_cam.make_current()
	_place_camera(0.0)


var _moved := {}               # CanvasLayer -> its offset before the hall
var _layers_t := 0.0


func _hide_layers() -> void:
	var post = _world.post if _world and is_instance_valid(_world) else null
	var stack = [[get_tree().root, 0]]
	while not stack.empty():
		var e = stack.pop_back()
		var n: Node = e[0]
		if n is CanvasLayer and n != self and not _moved.has(n):
			var is_post = false
			for c in n.get_children():
				if c is ColorRect and post and c.material == post:
					is_post = true
			if not is_post:
				_moved[n] = n.offset
				n.offset = Vector2(-100000, -100000)
		if e[1] < 3:
			for c in n.get_children():
				if not (c is Spatial):
					stack.append([c, e[1] + 1])
				elif c == _world:
					stack.append([c, e[1] + 1])


func _all(n: Node) -> Array:
	var out = []
	for c in n.get_children():
		out.append(c)
		out += _all(c)
	return out


## Everything the hall switched off comes back (if it still exists).
func _restore() -> void:
	for l in _moved:
		if is_instance_valid(l):
			l.offset = _moved[l]
	_moved = {}
	for h in _hidden:
		if is_instance_valid(h[0]):
			h[0].set(h[1], true)
	_hidden = []
	if _world and is_instance_valid(_world):
		_world.get_world().environment = _old_env
		if _world.post:
			_world.post.set_shader_param("intensity", _post_base)
	if _hall and is_instance_valid(_hall):
		_hall.queue_free()
	_hall = null


func _mat(tex: String, scale: float, tint: Color) -> SpatialMaterial:
	var m = SpatialMaterial.new()
	m.albedo_texture = load(tex)
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = 0.95
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance:
	var mi = MeshInstance.new()
	var cm = CubeMesh.new()
	cm.size = size
	mi.mesh = cm
	mi.material_override = mat
	mi.translation = pos
	parent.add_child(mi)
	return mi


func _pinned(parent: Node, tex: String, size: Vector2, pos: Vector3, roll: float) -> void:
	var m = SpatialMaterial.new()
	m.albedo_texture = load(tex)
	m.roughness = 0.8
	var q = QuadMesh.new()
	q.size = size
	var mi = MeshInstance.new()
	mi.mesh = q
	mi.material_override = m
	mi.translation = pos
	mi.rotation_degrees = Vector3(0, 0, roll)
	parent.add_child(mi)
	var pin = SpatialMaterial.new()
	pin.albedo_color = Color(0.75, 0.08, 0.06)
	var s = SphereMesh.new()
	s.radius = 0.012
	s.height = 0.024
	for px in [-0.42, 0.42]:
		var p = MeshInstance.new()
		p.mesh = s
		p.material_override = pin
		p.translation = pos + Vector3(px * size.x, size.y * 0.44, 0.012)
		parent.add_child(p)


func _place_camera(t: float) -> void:
	var a = PATH[0]
	var b = PATH[0]
	for i in PATH.size():
		if PATH[i][0] <= t:
			a = PATH[i]
			b = PATH[min(i + 1, PATH.size() - 1)]
	var span = max(0.001, b[0] - a[0])
	var k = smoothstep(0.0, 1.0, clamp((t - a[0]) / span, 0.0, 1.0))
	var pos: Vector3 = a[1].linear_interpolate(b[1], k)
	var look: Vector3 = a[2].linear_interpolate(b[2], k)
	# walking: a soft step bob that settles as you stop
	var walk = 1.0 - smoothstep(9.0, 10.8, t)
	pos += Vector3(sin(t * 3.4) * 0.018, abs(sin(t * 3.4)) * 0.03 - 0.015, 0) * walk
	# breathing when still
	pos.y += sin(t * 1.3) * 0.006
	_cam.look_at_from_position(HALL_AT + pos, HALL_AT + look, Vector3.UP)


# ------------------------------------------------------------------ the picture on top
func _build_ui() -> void:
	# the goggles' own hud (it goes when they come off)
	_hud = Control.new()
	UI.full_rect(_hud)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	var tl = VBoxContainer.new()
	tl.rect_position = Vector2(44, 36)
	_hud.add_child(tl)
	tl.add_child(UI.label("hush · nv-7", 18, UI.WHITE, "medium"))
	tl.add_child(UI.label("● rec", 15, UI.RED, "medium"))
	_timecode = UI.label("03:00:00:00", 15, UI.SOFT, "light")
	tl.add_child(_timecode)
	tl.add_child(UI.label("operative 03 · relay · earth", 15, UI.FAINT, "light"))
	var tr = UI.label("ir · on · auto gain", 15, UI.FAINT, "light", Label.ALIGN_RIGHT)
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.margin_left = -300
	tr.margin_right = -44
	tr.margin_top = 40
	_hud.add_child(tr)
	# subtitles, the game's island style
	_sub_box = PanelContainer.new()
	_sub_box.add_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.62), 16))
	_sub_box.anchor_left = 0.5
	_sub_box.anchor_right = 0.5
	_sub_box.anchor_top = 1.0
	_sub_box.anchor_bottom = 1.0
	_sub_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub_box.margin_bottom = -70
	_sub_box.modulate.a = 0.0
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub_box)
	_sub = UI.label("", 22, UI.WHITE, "light", Label.ALIGN_CENTER)
	_sub.autowrap = true
	_sub.rect_min_size = Vector2(0, 0)
	_sub_box.add_child(_sub)
	# black: the fade in, the cut, the card, the credits
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 1)
	UI.full_rect(_black)
	_black.mouse_filter = Control.MOUSE_FILTER_STOP     # nothing under the ending gets clicked
	add_child(_black)
	_card = UI.label(CARD, 26, UI.WHITE, "xlight", Label.ALIGN_CENTER)
	UI.full_rect(_card)
	_card.valign = Label.VALIGN_CENTER
	_card.autowrap = true
	_card.modulate.a = 0.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	_build_credits()
	_skip = UI.button("skip ›", self, "_finish", [], 18)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.margin_left = -150
	_skip.margin_right = -30
	_skip.margin_top = -66
	_skip.margin_bottom = -24
	_skip.align = Button.ALIGN_RIGHT
	_skip.modulate.a = 0.0
	add_child(_skip)
	# the black starts opaque and lifts: you come to in the hall
	var tw = create_tween()
	tw.tween_property(_black, "color:a", 0.0, 2.6).set_delay(0.3)
	tw.parallel().tween_property(_skip, "modulate:a", 0.6, 1.0).set_delay(2.0)


func _build_credits() -> void:
	_credits_root = Control.new()
	UI.full_rect(_credits_root)
	_credits_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credits_root.visible = false
	add_child(_credits_root)
	_credits = VBoxContainer.new()
	_credits.anchor_left = 0.5
	_credits.anchor_right = 0.5
	_credits.margin_left = -460
	_credits.margin_right = 460
	_credits.add_constant_override("separation", 6)
	_credits_root.add_child(_credits)
	for c in CREDITS:
		var text: String = c[0]
		var l: Label
		match c[1]:
			"title":
				l = UI.label(text, 120, UI.WHITE, "thin", Label.ALIGN_CENTER)
			"role":
				l = UI.label(text, 16, UI.AMBER, "medium", Label.ALIGN_CENTER)
			"name":
				l = UI.label(text, 36, UI.WHITE, "light", Label.ALIGN_CENTER)
			"small":
				l = UI.label(text, 20, UI.SOFT, "light", Label.ALIGN_CENTER)
			"note":
				l = UI.label(text, 16, UI.FAINT, "light", Label.ALIGN_CENTER)
			"end":
				l = UI.label(text, 30, UI.WHITE, "xlight", Label.ALIGN_CENTER)
				_end_line = l
			"gap2":
				l = UI.label("", 16, UI.FAINT)
				l.rect_min_size = Vector2(0, 150)
			_:
				l = UI.label("", 16, UI.FAINT)
				l.rect_min_size = Vector2(0, 48)
		l.autowrap = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_credits.add_child(l)


func _say(who: String, text: String, dur: float) -> void:
	_sub.text = (who + ":   " + text) if who != "" else text
	var w = clamp(_sub.get_font("font").get_string_size(_sub.text).x + 40.0, 220.0, min(980.0, _view().x - 80.0))
	_sub.rect_min_size = Vector2(w - 36.0, 0)
	_sub_box.margin_left = -w / 2.0
	_sub_box.margin_right = w / 2.0
	_sub_t = dur
	var tw = create_tween()
	tw.tween_property(_sub_box, "modulate:a", 1.0, 0.25)


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size


# ------------------------------------------------------------------ the clock
func _once(key: String, at: float) -> bool:
	if _t >= at and not _fired.has(key):
		_fired[key] = true
		return true
	return false


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_quiet_game(true)
	if _sub_t > 0.0:
		_sub_t -= delta
		if _sub_t <= 0.0:
			var tw = create_tween()
			tw.tween_property(_sub_box, "modulate:a", 0.0, 0.4)
	if _phase == "epilogue":
		_epilogue()
	elif _phase == "credits":
		_roll(delta)


func _epilogue() -> void:
	if _t < 29.6 and (_hall == null or not is_instance_valid(_hall)):
		_t = 29.6                 # the round ended under us (multiplayer): cut to the card
	var t = _t
	if _hall and is_instance_valid(_hall):
		_place_camera(t)
		_calm_filter()
		_layers_t -= get_process_delta_time()
		if _layers_t <= 0.0:
			_layers_t = 0.5
			_hide_layers()
	var secs = int(t)
	_timecode.text = "03:00:%02d:%02d" % [secs, int(fmod(t, 1.0) * 25.0)]
	for i in LINES.size():
		var ln = LINES[i]
		if _once("line%d" % i, ln[0]):
			_say(ln[1], ln[2], ln[3])
	# the goggles unlock and come off
	if _once("off", 10.4):
		_play("nv_off", -4.0)
		_fade_out("nv_hum", 0.6)
		var tw = create_tween()
		tw.tween_method(self, "_goggles", 1.0, 0.0, 1.6).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_hud, "modulate:a", 0.0, 0.6)
	# the lights behind you go out, one by one
	for k in _lamps.size():
		if _once("lamp%d" % k, 23.2 + k * 0.55):
			var lamp = _lamps[k]
			if not is_instance_valid(lamp[0]):
				continue
			lamp[0].light_energy = 0.0
			lamp[1].albedo_color = Color(0.12, 0.12, 0.1)
			_play("flash_off", -6.0, 0.8)
			if k == _lamps.size() - 1:
				_fade_out("fridge_hum", 0.05)
				var tw2 = create_tween()
				tw2.tween_property(_env, "ambient_light_energy", 0.03, 1.2)
	# far away, he knocks
	for k in 3:
		if _once("knock%d" % k, 26.6 + k * 0.32):
			_play("tung_%d" % k, -8.0, 0.85)
	if _once("voice", 28.0):
		_play("sahur_low", -6.0)
	# cut. the card. the credits
	if _once("cut", 29.6):
		_black.color.a = 1.0
		_sub_box.modulate.a = 0.0
		_sub_t = 0.0
	if _once("card", 30.8):
		var tw3 = create_tween()
		tw3.tween_property(_card, "modulate:a", 1.0, 1.4)
		tw3.tween_interval(2.0)
		tw3.tween_property(_card, "modulate:a", 0.0, 1.2)
	if _once("music", 35.0):
		var m = _player(MUSIC, -60.0)
		m.play()
		_players["music"] = m
		var tw4 = create_tween()
		tw4.tween_property(m, "volume_db", -5.0, 2.5)
	if _t >= 35.6:
		_phase = "credits"
		_restore()
		_credits_root.visible = true
		yield(get_tree(), "idle_frame")      # let the column size itself first
		_credits.rect_position.y = _view().y + 20.0


## The run keeps driving its filter every frame (auto gain, danger, madness...): in the hall
## only the goggles' look itself stays, and their auto gain must not light up the dark.
func _calm_filter() -> void:
	if not (_world and is_instance_valid(_world) and _world.post):
		return
	for k in ["nv", "danger", "madness", "flash", "pulse", "vhs", "invert", "radial"]:
		_world.post.set_shader_param(k, 0.0)
	_world.post.set_shader_param("blur_dir", Vector2.ZERO)


func _goggles(a: float) -> void:
	if _world and is_instance_valid(_world) and _world.post:
		_world.post.set_shader_param("intensity", _post_base * a)


func _roll(delta: float) -> void:
	if _end_line == null:
		return
	var stop = _view().y / 2.0 - (_end_line.rect_position.y + _end_line.rect_size.y / 2.0)
	if _credits.rect_position.y > stop:
		_credits.rect_position.y = max(stop, _credits.rect_position.y - 46.0 * delta)
		return
	_hold += delta
	if _hold > 5.0:
		_finish()


# ------------------------------------------------------------------ the way out
func _input(event: InputEvent) -> void:
	if _done:
		return
	var skip = event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_XBOX_B, JOY_START])
	if skip and _t > 1.0:
		_finish()
	# keys and buttons don't reach the game under the ending (clicks are stopped by the black)
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_tree().set_input_as_handled()


func _finish() -> void:
	if _done:
		return
	_done = true
	for k in _players.keys():
		_fade_out(k, 1.2)
	var fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	UI.full_rect(fade)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	var tw = create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.9)
	tw.tween_callback(self, "_finished")


func _finished() -> void:
	_restore()
	_quiet_game(false)
	Input.set_mouse_mode(_mouse_before)
	emit_signal("finished")
	queue_free()
