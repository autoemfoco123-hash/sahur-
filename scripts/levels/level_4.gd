extends LevelBase
## SECTOR 4 — JUPITER. (Godot 3)
## Behind 6-7 Ultra's door the run does not end: a small white relay room, and in it the Khaby
## Lame Mechanism, rebuilt by hush. It tells you where the keys came from (they are taking the
## planets, and it started on Jupiter, in 2011, with a crew that never came back) and sends you up
## through its plate.
## Up there: a wrecked platform drifting in Jupiter's upper clouds, and the 2011 crew, still alive
## somehow: caseoh (the commander), forrest waldron, joe bartolozzi, darren watkins jr. and mateo
## o algo. Each one gives you a job over the radio; every time you finish one, the keys take
## whoever asked. In the end only caseoh is left: get him to the lander's beacon, and the
## mechanism brings you both home. That is the end of the run.
## The keys here are sector 1's (keys.gd): they only move while nobody is looking at them. More of
## them wake up every time the crew loses someone.
## (A fan parody of the "2011 Jupiter Incident" meme. The streamers named are real people: they
## appear only as names on suits and lines on the radio, no voices, no faces, and they are fine.)

const KhabyAI := preload("res://scripts/enemies/khaby.gd")
const KeysAI := preload("res://scripts/enemies/keys.gd")
const CrewAI := preload("res://scripts/enemies/crew.gd")
const KL4 := preload("res://scripts/khaby_lines4.gd")
const T = 0.28
const ROOM = Vector2(14.0, 12.0)       # the relay room (x along the run, z across)
const ROOM_H = 3.2
const PLATE = Vector2(10.5, 3.4)       # the mechanism's plate, from the room's west wall / entry z
const PLATE_R = 1.25
const DECK = 56.0                      # the platform (square)
const DECK_AT = Vector2(60.0, 36.0)    # its centre, from the sector origin (x, z)
const UP = 500.0                       # how high above the relay room it drifts
const ARRIVE = Vector2(-21, -20)       # spots on the deck, from its centre
const HAB = Vector2(-18, -6)
const ANTENNA = Vector2(19, -18)
const GENERATOR = Vector2(-19, 15)
const LANDER = Vector2(15, 12)
const BEACON = Vector2(11, 9)          # where the commander has to get to
const CRASH = Vector2(23, 23)
const KEY_SPOTS = [Vector2(2, -2), Vector2(10, -8), Vector2(-6, 8), Vector2(22, 2), Vector2(-14, 3), Vector2(6, 22), Vector2(-4, 24), Vector2(24, -24)]
const CRATES = [[Vector2(-4, -16), 0.3], [Vector2(6, -4), 1.2], [Vector2(-10, 4), 0.0], [Vector2(0, 14), 0.8], [Vector2(-23, 6), 1.57], [Vector2(12, -24), 0.2]]
const CREW = [
	["caseoh", Color(1.0, 0.78, 0.25), Vector2(-13, -15)],
	["forrest waldron", Color(0.35, 0.8, 1.0), Vector2(16, -15)],
	["joe bartolozzi", Color(0.55, 1.0, 0.5), Vector2(-16, 12)],
	["darren watkins jr.", Color(1.0, 0.45, 0.4), Vector2(11, 7)],
	["mateo o algo", Color(0.85, 0.6, 1.0), Vector2(-12, -4)],
]
# who says what, and when: the intro, then for each stage what they ask and what they say when
# it is done (the last thing three of them ever say)
const INTRO = [
	["caseoh", "whoa. WHOA. where did you come from? you just... showed up. out of nothing."],
	["caseoh", "hush? never heard of it. what year do you think it is? it's 2011. we landed three days ago."],
	["caseoh", "wait. you're from after this. aren't you. okay. don't tell me how it ends."],
	["caseoh", "since we landed: those things. the keys. they only move when nobody's looking. we take turns watching."],
	["caseoh", "you came to help? then help. everybody's got a job. forrest first."],
]
const ASK = {
	1: [["forrest waldron", "comms are dead. three relays at the foot of the antenna. switch them on and we can call earth."]],
	2: [["joe bartolozzi", "the generator keeps dying. somebody has to hold the breaker while it spins up. ten seconds. don't let them near you."]],
	3: [["darren watkins jr.", "i'm not flying anything blind. get me a clear photo of one of those things. close. a good one."]],
	4: [["mateo o algo", "my sample case is at the crash site, out on the edge. everything we learned is in it. bring it back."], ["mateo o algo", "careful. the railing is gone out there."]],
	5: [["caseoh", "it's just me now."], ["caseoh", "you knew. you came from after. you knew this was gonna happen to them."], ["caseoh", "the lander's beacon can reach your machine. get me to the lander. don't look away from them. not once."]],
}
const DONE = {
	1: [["forrest waldron", "signal! we have a signal! earth, this is forrest waldron, we are—"]],
	2: [["joe bartolozzi", "it's running. it's actually running! okay. okay. we're gonna make it."]],
	3: [["darren watkins jr.", "that's not a key. that has a face. why does it have a face?"]],
	4: [["mateo o algo", "they're a map. every key opens a planet. jupiter was the first door."], ["mateo o algo", "earth is next. there's already a way down: under an office, behind a door that answers when you shout."], ["mateo o algo", "caseoh, tell them i'm sor—"]],
	5: [["caseoh", "beacon's on. machine, if you can hear me... take me with them. get me out of 2011."]],
}
const MISSION = {
	1: ["relays", "forrest: switch on the 3 relays at the antenna", 3, "count"],
	2: ["generator", "joe: hold the generator's breaker", 10, "secs"],
	3: ["photo", "darren: a clear photo of a key, 70+", 70, "best"],
	4: ["sample", "mateo: bring back his sample case (crash site)", 1, ""],
	5: ["lander", "caseoh: get the commander to the lander", 1, ""],
}
const KEYS_AWAKE = [0, 2, 3, 4, 5, 7]  # keys hunting during each stage
const RETRIES = 3                      # hush sends you back up this many times per job
const ROOM_ENV = {
	"bg": Color(0.02, 0.02, 0.02), "ambient": Color(0.95, 0.97, 1.0), "ambient_energy": 0.55,
	"fog_color": Color(0.05, 0.05, 0.06), "fog_begin": 12.0, "fog_end": 45.0, "fog_curve": 1.0,
	"tint": Vector3(1.0, 1.0, 1.02), "contrast": 1.05, "saturation": 0.95,
}
const JUPITER_ENV = {
	"sky": "res://textures/sky_jupiter.png", "sky_contribution": 0.5,
	"ambient": Color(1.0, 0.8, 0.6), "ambient_energy": 0.6,
	"fog_color": Color(0.76, 0.55, 0.36), "fog_begin": 25.0, "fog_end": 320.0, "fog_curve": 1.3,
	"fog_sun_color": Color(1.0, 0.82, 0.6), "fog_sun_amount": 0.25,
	"tint": Vector3(1.04, 0.99, 0.92), "contrast": 1.06, "saturation": 1.0,
}

var khaby
var crew = []
var keys = []
var stage = -1                 # -1 nobody up there yet · 0 intro · 1..5 a job · 6 going home
var deck_y = 0.0
var _room_z = 0.0
var _queue = []                # server: [seconds, type, args]
var _relays = {}
var _gen = 0.0
var _sample_taken = false
var _brief_t = -1.0            # every machine: seconds into the mechanism's briefing
var _brief_line = -1
var _lines = []                # every machine: radio lines to show [start ms, who, text, seconds]
var _line_on = -1
var _where = ""                # the local operative: "room" / "jupiter"
var _jsun: DirectionalLight
var _lamps = []
var _blackout = 0.0
var _bolt_t = 12.0
var _relay_nodes = []
var _gen_lamp: OmniLight
var _gen_fan: Spatial
var _case: Spatial
var _ping_t = 0.0
var _reinf = RETRIES
var _holding = false


func build() -> void:
	revive_after = 25.0
	has_exit_door = false          # the run ends at the lander's beacon
	view_far = 140.0
	boot_goggles = true
	greeter = ""
	chalk = Color(0.12, 0.12, 0.12, 0.95)
	_room_z = entry_z if has_entry else origin.z + DECK_AT.y
	extent = Vector2(DECK_AT.x + DECK * 0.5 + 4.0, max(_room_z - origin.z + ROOM.y, DECK_AT.y + DECK * 0.5 + 4.0))
	deck_y = origin.y + UP
	env(ROOM_ENV)
	make_nav(DECK_AT - Vector2(DECK, DECK) * 0.5, DECK_AT + Vector2(DECK, DECK) * 0.5, 1.0)
	_build_room()
	_build_deck()
	var sp = Vector3(origin.x + 2.2, 0.2, _room_z)
	spawn_player(sp, -PI * 0.5)
	arrive_pos = Vector3(origin.x + 1.2, 0.2, _room_z)
	arrive_yaw = -PI * 0.5
	# the mechanism, facing the door
	khaby = enemy(KhabyAI, "khaby", Vector3(origin.x + 7.5, 0.0, _room_z), false)
	khaby.rotation.y = PI * 0.5
	# the crew, at their posts
	for i in CREW.size():
		var c = enemy(CrewAI, "crew", _deck(CREW[i][2]) + Vector3(0, 0.1, 0), false)
		c.dress(CREW[i][0], CREW[i][1])
		c.post = _deck(CREW[i][2])
		crew.append(c)
	# the keys: statues until the crew starts losing people
	for p in KEY_SPOTS:
		var k = enemy(KeysAI, "keys", _deck(p) + Vector3(0, 0.05, 0))
		k.dormant = 1e9
		k.reach_y = 30.0           # (nobody down in the relay room is theirs)
		keys.append(k)
	ending_text = "the mechanism pulled you back out of 2011, and caseoh came with you:\nthe only one of the crew who ever made it home.\nforrest, joe, darren and mateo stayed on jupiter. they always did.\n\nmateo's notes say earth is next.\nthe keys already know the way down.\n\n(a fan parody of the 2011 jupiter incident meme.\nthe streamers named here are real people, and they are fine.)"
	if world.headless:
		return
	note(Vector3(origin.x + 3.0, 0.0, _room_z - 3.6), "hush · relay room · sector 4\n\nthe mechanism was found in pieces under the field.\nwe put it back together. it would not stop talking about jupiter.\n\nit has a plate. stand on it and you are somewhere else. somewhen else.\nwe sent a drone. it came back with one photo: clouds, a key, and a date. 2011.\n\nlisten to it. then go.")


func _deck(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(origin.x + DECK_AT.x + p.x, deck_y + y, origin.z + DECK_AT.y + p.y)


func _plate_pos() -> Vector3:
	return Vector3(origin.x + PLATE.x, 0.0, _room_z + PLATE.y)


# ------------------------------------------------------------------ the relay room
func _build_room() -> void:
	var white = Mats.std(Color(0.86, 0.87, 0.88), 0.7)
	var floor_m = Mats.std(Color(0.5, 0.51, 0.52), 0.8)
	var show = not world.headless
	var z0 = _room_z - ROOM.y * 0.5
	var c = Vector3(origin.x + ROOM.x * 0.5, 0, _room_z)
	Geo.solid(geo, Vector3(ROOM.x + 1, 0.4, ROOM.y + 1), c + Vector3(0, -0.2, 0), floor_m, null, show)
	Geo.solid(geo, Vector3(ROOM.x + 1, 0.4, ROOM.y + 1), c + Vector3(0, ROOM_H + 0.2, 0), white, null, show)
	Geo.solid(geo, Vector3(ROOM.x + T, ROOM_H, T), Vector3(c.x, ROOM_H * 0.5, z0), white, null, show)
	Geo.solid(geo, Vector3(ROOM.x + T, ROOM_H, T), Vector3(c.x, ROOM_H * 0.5, z0 + ROOM.y), white, null, show)
	Geo.solid(geo, Vector3(T, ROOM_H, ROOM.y + T), Vector3(origin.x + ROOM.x, ROOM_H * 0.5, _room_z), white, null, show)
	# the west wall, with the doorway the run came through
	var a = (_room_z - DOOR_W * 0.5) - z0
	var b = (z0 + ROOM.y) - (_room_z + DOOR_W * 0.5)
	Geo.solid(geo, Vector3(T, ROOM_H, a), Vector3(origin.x, ROOM_H * 0.5, z0 + a * 0.5), white, null, show)
	Geo.solid(geo, Vector3(T, ROOM_H, b), Vector3(origin.x, ROOM_H * 0.5, _room_z + DOOR_W * 0.5 + b * 0.5), white, null, show)
	Geo.solid(geo, Vector3(T, ROOM_H - DOOR_H, DOOR_W), Vector3(origin.x, (DOOR_H + ROOM_H) * 0.5, _room_z), white, null, show)
	if not show:
		return
	# light: two cold panels in the ceiling
	for dz in [-2.5, 2.5]:
		var l = Geo.omni(geo, Vector3(origin.x + 7.0, ROOM_H - 0.3, _room_z + dz), Color(0.92, 0.96, 1.0), 1.4, 9.0)
		Models.part(geo, Models.box(Vector3(1.2, 0.04, 0.6)), Mats.glow(Color(1, 1, 1), 3.0), Vector3(origin.x + 7.0, ROOM_H - 0.02, _room_z + dz))
	# the plate: a steel disc, a ring of light
	var pp = _plate_pos()
	Models.part(geo, Models.cyl(PLATE_R, PLATE_R + 0.1, 0.12, 40, 1), Mats.std(Color(0.62, 0.64, 0.67), 0.35, 0.5), pp + Vector3(0, 0.06, 0))
	var ring = Mats.glow(Color(0.55, 0.85, 1.0), 3.0)
	ring.flags_unshaded = true
	Models.part(geo, Models.torus(PLATE_R - 0.12, PLATE_R - 0.02, 48, 8), ring, pp + Vector3(0, 0.13, 0))
	var pl = Geo.omni(geo, pp + Vector3(0, 0.6, 0), Color(0.55, 0.85, 1.0), 1.0, 4.0)
	pl.light_cull_mask = 1 | Geo.VIS_ACTOR
	Geo.label3d(geo, "stand here", pp + Vector3(0, 0.15, PLATE_R + 0.25), 40, Color(0.55, 0.85, 1.0), PI).rotation = Vector3(-PI / 2, PI, 0)
	# cables from the mechanism to the plate, tape on its table
	var cable = Mats.std(Color(0.05, 0.05, 0.05), 0.6)
	Models.limb(geo, Vector3(origin.x + 7.9, 0.02, _room_z + 0.5), pp + Vector3(-0.9, 0.02, -0.6), 0.018, cable)
	Models.limb(geo, Vector3(origin.x + 7.7, 0.02, _room_z + 0.2), pp + Vector3(-0.6, 0.02, -1.0), 0.015, cable)


# ------------------------------------------------------------------ the platform
func _build_deck() -> void:
	var show = not world.headless
	var c = _deck(Vector2.ZERO)
	var metal = Mats.std(Color(0.46, 0.44, 0.42), 0.6, 0.5)
	if show:
		metal.albedo_texture = Mats.noise_tex()
		metal.uv1_triplanar = true
		metal.uv1_scale = Vector3.ONE / 9.0
	Geo.solid(geo, Vector3(DECK, 1.2, DECK), c + Vector3(0, -0.6, 0), metal, null, show)
	# railings all round, except the corner by the crash site (torn off)
	var rail_m = Mats.std(Color(0.3, 0.29, 0.28), 0.5, 0.6)
	var h = DECK * 0.5
	for s in [[Vector2(0, -h), true], [Vector2(-h, 0), false], [Vector2(0, h), true], [Vector2(h, 0), false]]:
		var along_x: bool = s[1]
		var segs = [[-h, h]]
		if s[0] == Vector2(0, h) or s[0] == Vector2(h, 0):
			segs = [[-h, 17.0]]               # the last metres before the crash corner are gone
		for sg in segs:
			var seg_len = sg[1] - sg[0]
			var mid = (sg[0] + sg[1]) * 0.5
			var p2 = Vector2(mid, s[0].y) if along_x else Vector2(s[0].x, mid)
			var size = Vector3(seg_len, 1.15, 0.12) if along_x else Vector3(0.12, 1.15, seg_len)
			var sb = Geo.solid(geo, size, _deck(p2, 0.575), null, nav, false)
			if show:
				Models.part(sb, Models.box(Vector3(size.x, 0.06, size.z)), rail_m, Vector3(0, 0.55, 0))
				Models.part(sb, Models.box(Vector3(size.x, 0.05, size.z)), rail_m, Vector3(0, 0.05, 0))
				var posts = int(seg_len / 3.0)
				for k in posts + 1:
					var u = sg[0] + seg_len * k / max(posts, 1)
					var pp = Vector2(u, s[0].y) if along_x else Vector2(s[0].x, u)
					Models.part(geo, Models.box(Vector3(0.1, 1.2, 0.1)), rail_m, _deck(pp, 0.6))
	# the hab dome: the crew's shelter
	var hab = _deck(HAB)
	var hb = StaticBody.new()
	hb.collision_layer = Geo.LAYER_WORLD
	geo.add_child(hb)
	hb.global_transform.origin = hab + Vector3(0, 2.0, 0)
	var hcs = CollisionShape.new()
	var hsh = CylinderShape.new()
	hsh.radius = 4.6
	hsh.height = 4.0
	hcs.shape = hsh
	hb.add_child(hcs)
	nav.block_box(hab, Vector3(9.4, 2, 9.4))
	# the antenna, the generator, the lander, the crates, the crash
	Geo.solid(geo, Vector3(2.4, 14.0, 2.4), _deck(ANTENNA, 7.0), null, nav, false)
	Geo.solid(geo, Vector3(3.2, 2.2, 2.0), _deck(GENERATOR, 1.1), null, nav, false)
	Geo.solid(geo, Vector3(4.4, 5.0, 4.4), _deck(LANDER, 2.5), null, nav, false)
	for cr in CRATES:
		var sb = Geo.solid(geo, Vector3(2.6, 2.6, 6.0), _deck(cr[0], 1.3), null, null, false)
		sb.rotation.y = cr[1]
		nav.block_box(_deck(cr[0]), Vector3(6.2, 2, 6.2) if abs(sin(cr[1])) > 0.4 else Vector3(2.8, 2, 6.2))
	# nothing walks off the edge on its own
	var hh = DECK * 0.5
	for e in [[Vector3(c.x, 0, c.z - hh), Vector3(DECK, 1, 1.2)], [Vector3(c.x, 0, c.z + hh), Vector3(DECK, 1, 1.2)], [Vector3(c.x - hh, 0, c.z), Vector3(1.2, 1, DECK)], [Vector3(c.x + hh, 0, c.z), Vector3(1.2, 1, DECK)]]:
		nav.block_box(e[0], e[1])
	if not show:
		return
	_deck_visuals(metal, rail_m)


func _deck_visuals(metal: Material, rail_m: Material) -> void:
	var white = Mats.std(Color(0.88, 0.87, 0.84), 0.55, 0.2)
	var dark = Mats.std(Color(0.12, 0.11, 0.1), 0.7, 0.3)
	var burnt = Mats.std(Color(0.16, 0.13, 0.11), 0.9)
	var orange = Mats.std(Color(0.95, 0.42, 0.08), 0.5)
	# the dome
	var dm = SphereMesh.new()
	dm.radius = 4.8
	dm.height = 4.8
	dm.is_hemisphere = true
	dm.radial_segments = 32
	dm.rings = 12
	Models.part(geo, dm, white, _deck(HAB))
	Models.part(geo, Models.box(Vector3(1.4, 2.1, 0.4)), dark, _deck(HAB + Vector2(2.6, 3.6), 1.05), Vector3(0, -35, 0))
	Geo.label3d(geo, "hab 1 · 2011", _deck(HAB + Vector2(0, 4.5), 2.0), 60, Color(0.2, 0.2, 0.2), 0.0)
	# the antenna: four legs, braces, a dish, a red light
	var a = _deck(ANTENNA)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Models.limb(geo, a + Vector3(sx * 1.2, 0, sz * 1.2), a + Vector3(sx * 0.35, 14.0, sz * 0.35), 0.07, rail_m)
	for k in 6:
		var y = 1.5 + k * 2.2
		var r = lerp(1.15, 0.45, y / 14.0)
		Models.part(geo, Models.box(Vector3(r * 2.0, 0.06, 0.06)), rail_m, a + Vector3(0, y, -r))
		Models.part(geo, Models.box(Vector3(r * 2.0, 0.06, 0.06)), rail_m, a + Vector3(0, y, r))
		Models.part(geo, Models.box(Vector3(0.06, 0.06, r * 2.0)), rail_m, a + Vector3(-r, y, 0))
		Models.part(geo, Models.box(Vector3(0.06, 0.06, r * 2.0)), rail_m, a + Vector3(r, y, 0))
	Models.part(geo, Models.cyl(2.2, 0.3, 0.9, 28, 1), white, a + Vector3(0, 14.4, 0), Vector3(60, 30, 0))
	var red = Mats.glow(Color(1.0, 0.1, 0.05), 4.0)
	red.flags_unshaded = true
	Models.part(geo, Models.sphere(0.15), red, a + Vector3(0, 15.2, 0))
	# its three relays, round the foot
	for i in 3:
		var ang = -0.9 + i * 0.9
		var rp = a + Vector3(sin(ang) * 2.6, 0, cos(ang) * 2.6) * -1.0 + Vector3(0, 0.6, 0)
		var box = Models.part(geo, Models.box(Vector3(0.6, 1.2, 0.4)), dark, rp)
		var lm = Mats.glow(Color(1.0, 0.15, 0.1), 3.0)
		lm.flags_unshaded = true
		var led = Models.part(geo, Models.box(Vector3(0.14, 0.14, 0.42)), lm, rp + Vector3(0, 0.35, 0))
		_relay_nodes.append(led)
		if player():
			Interactable.make(world, rp + Vector3(0, 0.3, 0), 0.7, "switch on the relay", self, "_use_relay", [i], false)
	# the generator: a box, a fan, a breaker, a lamp
	var g = _deck(GENERATOR)
	Models.part(geo, Models.box(Vector3(3.2, 2.2, 2.0)), Mats.std(Color(0.35, 0.37, 0.3), 0.6, 0.4), g + Vector3(0, 1.1, 0))
	_gen_fan = Spatial.new()
	geo.add_child(_gen_fan)
	_gen_fan.global_transform.origin = g + Vector3(0, 1.2, -1.02)
	for k in 4:
		Models.part(_gen_fan, Models.box(Vector3(0.12, 1.4, 0.04)), dark, Vector3.ZERO, Vector3(0, 0, k * 45))
	Models.part(geo, Models.box(Vector3(0.12, 0.9, 0.12)), orange, g + Vector3(1.9, 0.9, 0), Vector3(0, 0, 25))
	Geo.label3d(geo, "breaker", g + Vector3(1.9, 1.6, 0), 40, Color(0.95, 0.5, 0.1)).billboard = SpatialMaterial.BILLBOARD_ENABLED
	_gen_lamp = Geo.omni(geo, g + Vector3(0, 2.6, 0), Color(1.0, 0.85, 0.5), 0.0, 9.0)
	# the lander of 2011: on its side, burnt
	var l = _deck(LANDER)
	var body = Spatial.new()
	geo.add_child(body)
	body.global_transform.origin = l + Vector3(0, 2.2, 0)
	body.rotation = Vector3(0.25, 0.6, 0.18)
	Models.part(body, Models.cyl(1.9, 2.1, 4.2, 28, 2), white, Vector3.ZERO)
	Models.part(body, Models.cyl(0.4, 1.9, 2.2, 28, 2), white, Vector3(0, 3.2, 0))
	Models.part(body, Models.cyl(2.12, 2.12, 0.5, 28, 1), orange, Vector3(0, 0.9, 0))
	Models.part(body, Models.cyl(1.4, 2.2, 1.0, 28, 1), burnt, Vector3(0, -2.5, 0))
	for k in 3:
		var ang = k * TAU / 3.0
		Models.limb(body, Vector3(sin(ang) * 1.8, -1.6, cos(ang) * 1.8), Vector3(sin(ang) * 3.0, -3.2, cos(ang) * 3.0), 0.08, rail_m)
	Geo.label3d(body, "2011", Vector3(0, 0.2, -2.12), 120, Color(0.15, 0.15, 0.15), PI)
	var scorch = Mats.unshaded(Color(0.06, 0.05, 0.045, 0.75))
	Models.part(geo, Models.cyl(4.0, 4.0, 0.02, 32, 1), scorch, l + Vector3(0, 0.02, 0))
	# the beacon the commander needs
	var bp = _deck(BEACON)
	Models.part(geo, Models.box(Vector3(0.5, 1.1, 0.5)), dark, bp + Vector3(0, 0.55, 0))
	var bl = Mats.glow(Color(0.55, 0.85, 1.0), 3.0)
	bl.flags_unshaded = true
	Models.part(geo, Models.sphere(0.14), bl, bp + Vector3(0, 1.2, 0))
	Geo.label3d(geo, "beacon", bp + Vector3(0, 1.6, 0), 44, Color(0.55, 0.85, 1.0)).billboard = SpatialMaterial.BILLBOARD_ENABLED
	# crates
	for cr in CRATES:
		var box = Models.part(geo, Models.box(Vector3(2.6, 2.6, 6.0)), Mats.std(Color(0.55, 0.32, 0.12) if cr[1] > 1.0 else Color(0.3, 0.33, 0.36), 0.7, 0.3), _deck(cr[0], 1.3))
		box.rotation.y = cr[1]
	# the crash site: torn panels, the case
	for k in 5:
		var p = CRASH + Vector2(-3 + k * 1.4, -2 + (k % 2) * 2.5)
		var pnl = Models.part(geo, Models.box(Vector3(1.8, 0.06, 1.2)), burnt, _deck(p, 0.3))
		pnl.rotation = Vector3(0.4 * (k - 2), k * 0.9, 0.3)
	_case = Spatial.new()
	geo.add_child(_case)
	_case.global_transform.origin = _deck(CRASH + Vector2(1.5, 1.5), 0.2)
	Models.part(_case, Models.box(Vector3(0.7, 0.4, 0.45)), orange, Vector3.ZERO)
	var cl = Mats.glow(Color(1.0, 0.9, 0.5), 3.0)
	cl.flags_unshaded = true
	Models.part(_case, Models.sphere(0.06), cl, Vector3(0, 0.24, 0))
	if player():
		Interactable.make(world, _case.global_transform.origin + Vector3(0, 0.3, 0), 0.8, "take mateo's sample case", self, "_use_case", [], false)
	# where the plate drops you
	var ap = _deck(ARRIVE)
	var ring = Mats.glow(Color(0.55, 0.85, 1.0), 2.5)
	ring.flags_unshaded = true
	Models.part(geo, Models.torus(PLATE_R - 0.12, PLATE_R - 0.02, 48, 8), ring, ap + Vector3(0, 0.04, 0))
	# deck lamps, warm
	var bulb = Mats.glow(Color(1.0, 0.85, 0.6), 3.0)
	bulb.flags_unshaded = true
	for p in [Vector2(-25, -25), Vector2(20, -20), Vector2(-20, 20), Vector2(20, 20), Vector2(0, 0), Vector2(-4, -24)]:
		Models.part(geo, Models.cyl(0.08, 0.1, 3.2, 8, 1), rail_m, _deck(p, 1.6))
		var lamp = Geo.omni(geo, _deck(p, 3.4), Color(1.0, 0.82, 0.55), 1.2, 13.0)
		lamp.add_to_group("lamp")          # (weak PCs keep only the nearest few on)
		_lamps.append(lamp)
		Models.part(geo, Models.sphere(0.16, -1.0, 12, 6), bulb, _deck(p, 3.28))
	# the far sun (only lights anything while you are up there)
	_jsun = DirectionalLight.new()
	_jsun.light_color = Color(1.0, 0.86, 0.68)
	_jsun.light_energy = 0.9
	_jsun.shadow_enabled = int(Game.settings.gfx) >= 2
	geo.add_child(_jsun)
	_jsun.rotation_degrees = Vector3(-40, 140, 0)
	_jsun.visible = false
	# the cloud deck far below, drifting
	var cm = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D clouds : hint_albedo;
varying vec3 wp;
void vertex() { wp = (WORLD_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wp.xz / 420.0 + vec2(TIME * 0.004, TIME * 0.0012);
	vec3 a = texture(clouds, uv).rgb;
	vec3 b = texture(clouds, uv * 2.7 + vec2(0.3, TIME * 0.003)).rgb;
	ALBEDO = mix(a, b, 0.35) * 0.95;
}
"""
	cm.shader = sh
	cm.set_shader_param("clouds", load("res://textures/clouds_jupiter.png"))
	var pm = PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	var cloud = MeshInstance.new()
	cloud.mesh = pm
	cloud.material_override = cm
	cloud.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	geo.add_child(cloud)
	cloud.global_transform.origin = Vector3(_deck(Vector2.ZERO).x, deck_y - 45.0, _deck(Vector2.ZERO).z)
	Models.set_layers(geo, 1 | Geo.VIS_ACTOR)


# ------------------------------------------------------------------ arriving
func enter(boot: bool) -> void:
	_where = ""
	_place_look()
	if boot:
		boot_goggles_now()


## Somebody walked in: the mechanism talks (not again for a team sent back to this door).
func start_wave() -> void:
	wave_started = true
	if authority() and _brief_t < 0.0 and Net.pending_note == "":
		_queue.append([1.5, "brief", []])


func killer_id() -> String:
	return "keys"


## Only the end of the job opens the way home.
func exit_locked() -> bool:
	return stage < 6


func _all_done() -> void:
	pass       # (each job is its own little list: nothing opens until the commander is home)


func _on_jupiter() -> bool:
	return player() != null and player().global_transform.origin.y > deck_y - 100.0


## The local operative changed places (the plate, a revive): the look and the sound of it.
func _place_look() -> void:
	if not here() or player() == null:
		return
	var w = "jupiter" if _on_jupiter() else "room"
	if w == _where:
		return
	_where = w
	if w == "jupiter":
		world.override_env(JUPITER_ENV, 0.5)
		ambient("amb_jupiter", -3.0, "", -30.0)
		Audio.set_reverb(0.3, 0.08)
		player().step_sound = "step_concrete"
		world.set_dust(0)
		if _jsun:
			_jsun.visible = true
	else:
		world.override_env(ROOM_ENV, 0.3)
		ambient("amb_cold", -12.0, "", -30.0)
		Audio.set_reverb(0.35, 0.18)
		player().step_sound = "step_concrete"
		if _jsun:
			_jsun.visible = false


# ------------------------------------------------------------------ the server's story
func _physics_process(delta: float) -> void:
	if not authority():
		return
	for q in _queue.duplicate():
		q[0] -= delta
		if q[0] <= 0.0:
			_queue.erase(q)
			_emit(q[1], q[2])
			_after(q[1], q[2])
	var up = []
	for t in world.targets(index):
		if t.pos.y > deck_y - 30.0:
			up.append(t)
	if stage == -1 and not up.empty():
		stage = 0
		_emit("intro", [])
		_queue.append([_say_len(INTRO) + 0.6, "stage", [1]])
	if stage >= 1 and stage <= 5 and _done(stage):
		_check(stage)
	# joe's job: someone holds the breaker
	if stage == 2 and not _done(2):
		var who = -1
		for t in up:
			if _flat(t.pos, _deck(GENERATOR + Vector2(1.9, 0))) < 2.8:
				who = t.id
		if who >= 0:
			var before = int(_gen)
			_gen += delta
			if int(_gen) != before:
				mission_set("generator", float(int(_gen)), who)
				_check(2)
	# the commander walks after you; at the beacon, it is over
	if stage == 5 and not _done(5) and crew.size() > 0 and is_instance_valid(crew[0]):
		crew[0].follow = true
		if _flat(crew[0].global_transform.origin, _deck(BEACON)) < 4.0:
			var near = -1
			var nd = 1e9
			for t in up:
				var d = _flat(t.pos, _deck(BEACON))
				if d < nd:
					nd = d
					near = t.id
			mission_set("lander", 1, near)
			_check(5)


## Server, right after an event went out: what follows from it.
func _after(type: String, args: Array) -> void:
	match type:
		"stage":
			var k: int = args[0]
			stage = k
			if "--sleepy-keys" in OS.get_cmdline_args():
				return             # (test servers: the keys never wake)
			# fewer of them for one operative alone
			var awake: int = KEYS_AWAKE[k]
			if not Net.active() or Net.round_ids().size() <= 1:
				awake = int(max(1, awake - 2))
			for i in keys.size():
				if i < awake and keys[i].dormant > 100.0:
					keys[i].dormant = 4.0 + i * 1.5
		"taken":
			var k: int = args[1]
			_queue.append([4.0, "stage", [k + 1]])


func _done(k: int) -> bool:
	var i = _mission_index(MISSION[k][0])
	return i >= 0 and missions[i].done


## Server: a job is finished: they say their piece, then the keys come (or, the last one, home).
func _check(k: int) -> void:
	if not _done(k) or stage != k:
		return
	stage = k + 100            # (busy: no job until the next one starts)
	_emit("done", [k])
	var wait = _say_len(DONE[k]) + 0.3
	if k == 5:
		stage = 6
		_revive_all()          # nobody is left behind: the fallen come back to the relay room
		_queue.append([wait, "home", []])
	else:
		# crew k asked for job k: and the keys take whoever asked
		_queue.append([wait - 0.4 if k == 4 else wait, "taken", [k, k]])


func on_request(pid: int, type: String, args: Array) -> void:
	var t = world.target_by_id(pid)
	match type:
		"relay":
			var i = int(args[0]) if args.size() > 0 else -1
			if stage != 1 or i < 0 or i > 2 or _relays.has(i) or t == null:
				return
			if _flat(t.pos, _relay_pos(i)) > 3.6:
				return
			_relays[i] = true
			_emit("relay", [i, pid])
			mission_set("relays", float(_relays.size()), pid)
			_check(1)
		"sample":
			if stage != 4 or _sample_taken or t == null or _flat(t.pos, _deck(CRASH + Vector2(1.5, 1.5))) > 3.6:
				return
			_sample_taken = true
			_emit("sample", [pid])
			mission_set("sample", 1, pid)
			_check(4)
		"photo":
			if stage != 3 or args.empty() or str(args[0]) != "keys":
				return
			mission_set("photo", max(mission_progress("photo"), float(args[1]) if args.size() > 1 else 0.0), pid)
			_check(3)


## Server (Net._check_round_end): everybody is down. While a job is on, hush sends the whole team
## back to the relay room a few times (each job), and the crew waits for them.
func round_hold() -> bool:
	if stage < 0 or stage == 6 or _reinf <= 0 or _holding:
		return _holding
	_reinf -= 1
	_holding = true
	_emit("reinforce", [_reinf])
	get_tree().create_timer(6.0).connect("timeout", self, "_revive_all")
	return true


func _revive_all() -> void:
	_holding = false
	if not Net.active():
		return
	for pid in Net.round_ids():
		var p = Net.players[pid]
		if not p.alive and not p.escaped:
			Net.event("revived", [pid, index])


## Offline (world.gd): you are down. Hush sends you back to the relay room a few times for each
## job; after that the run starts again at the door of this sector.
func offline_retry() -> bool:
	if stage >= 0 and stage != 6 and _reinf > 0:
		_reinf -= 1
		get_tree().create_timer(1.6).connect("timeout", self, "_said_reinf")
		return true
	if Game.LEVELS.has("4"):
		Game.current_level = "4"
	return false


func _said_reinf() -> void:
	if here():
		world.hud.subtitle("hush sent you back to the relay room.   %d more time%s for this job." % [_reinf, "" if _reinf == 1 else "s"], 4.0)


func _relay_pos(i: int) -> Vector3:
	var ang = -0.9 + i * 0.9
	return _deck(ANTENNA) + Vector3(sin(ang) * 2.6, 0, cos(ang) * 2.6) * -1.0


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ------------------------------------------------------------------ every machine
func _use_relay(i: int) -> void:
	if stage != 1:
		world.hud.subtitle("nothing happens.   forrest isn't ready for this yet." if stage < 1 else "it's already on.", 2.5)
		return
	if Net.active():
		Net.request("relay", [i])
	else:
		on_request(1, "relay", [i])


func _use_case() -> void:
	if stage != 4:
		world.hud.subtitle("an orange case, locked. somebody will want this." if stage < 4 else "", 2.5)
		return
	if Net.active():
		Net.request("sample")
	else:
		on_request(1, "sample", [])


func net_event(type: String, args: Array) -> void:
	match type:
		"brief":
			_brief_t = 0.0
			_brief_line = -1
		"intro":
			_radio(INTRO)
		"stage":
			var k: int = args[0]
			stage = k
			_reinf = RETRIES
			var m = MISSION[k]
			add_mission(m[0], m[1], m[2], m[3])
			world.missions_changed(self)
			_radio(ASK[k])
			if _where == "jupiter":
				Audio.play("ding", -6.0, 0.9)
		"done":
			_radio(DONE[args[0]])
		"relay":
			var i: int = args[0]
			if i < _relay_nodes.size() and is_instance_valid(_relay_nodes[i]):
				var m: SpatialMaterial = _relay_nodes[i].material_override
				m.albedo_color = Color(0.3, 1.0, 0.4)
				m.emission = m.albedo_color
				Audio.play_at("nv_on", _relay_pos(i) + Vector3(0, 1, 0), world, 2.0, 0.8, 30.0)
		"sample":
			if _case and is_instance_valid(_case):
				_case.visible = false
			if _where == "jupiter":
				Audio.play("pickup", -3.0, 0.8)
		"taken":
			var who: int = args[0]
			if who < crew.size() and is_instance_valid(crew[who]):
				crew[who].take()
			_lines = []
			if _where == "jupiter":
				_blackout = 1.8
				Audio.play("radio_static", 0.0, 0.9)
				Audio.play("stinger", -2.0, 0.8)
				for k in 4:
					get_tree().create_timer(0.2 + k * 0.28).connect("timeout", Audio, "play", ["key_hop", -2.0, rand_range(0.8, 1.1)])
				get_tree().create_timer(1.9).connect("timeout", world.hud, "subtitle", ["%s was taken.   the keys took them." % CREW[who][0], 4.0])
		"home":
			_go_home()
		"reinforce":
			_reinf = int(args[0])
			if here() or (world.player and world.my_out):
				world.hud.subtitle("hush is sending everybody back to the relay room.   %d more time%s." % [args[0], "" if int(args[0]) == 1 else "s"], 5.0)


## Radio lines, one after another, for whoever is up on the platform.
func _radio(list: Array) -> void:
	var t = OS.get_ticks_msec()
	if not _lines.empty():
		t = max(t, _lines[-1][0] + int(_lines[-1][3] * 1000.0))
	for ln in list:
		var d = _line_len(ln[1])
		_lines.append([t, ln[0], ln[1], d])
		t += int(d * 1000.0)


static func _line_len(text: String) -> float:
	return 1.6 + text.length() * 0.055


static func _say_len(list: Array) -> float:
	var s = 0.0
	for ln in list:
		s += _line_len(ln[1])
	return s


## The commander is at the beacon: the mechanism brings everyone still standing home.
func _go_home() -> void:
	if world.player == null or world.my_out or world.dying or world.completing:
		return
	if world.sector_at(player().global_transform.origin) != index:
		return
	world.flash(1.0)
	Audio.play("teleport", -2.0)
	if Net.active():
		Net.request("escaped")
	else:
		world.complete()


func _process(delta: float) -> void:
	if world.player == null:
		return
	var h = here()
	if h:
		_place_look()
	_brief_step(delta)
	_radio_step()
	if not h:
		return
	var p = player()
	var pos = p.global_transform.origin
	# the plate: stand on it and you are on jupiter
	if _where == "room" and not world.my_out and not world.dying and not world.completing:
		var pp = _plate_pos()
		if Vector2(pos.x - pp.x, pos.z - pp.z).length() < PLATE_R and pos.y < 1.5:
			_teleport()
			return
	if _where != "jupiter":
		return
	# off the edge: there is no ground on jupiter
	if pos.y < deck_y - 35.0 and not world.my_out and not world.dying and not world.completing:
		var msg = "you fell into jupiter.\nthere is no ground on jupiter. you are still falling."
		world.kill("keys", msg)
		if Net.active():
			Net.request("died", [msg])
	# the dark when someone is taken, lightning now and then
	if _blackout > 0.0:
		_blackout -= delta
	var dark = _blackout > 0.0
	if _jsun:
		_jsun.visible = not dark
	for l in _lamps:
		Geo.lamp_set_on(l, not dark and randf() > 0.004)
	_bolt_t -= delta
	if _bolt_t <= 0.0:
		_bolt_t = rand_range(14.0, 30.0)
		world.flash(0.25)
		if _jsun:
			_jsun.light_energy = 2.4
			get_tree().create_timer(0.12).connect("timeout", self, "_unbolt")
		get_tree().create_timer(rand_range(0.6, 1.6)).connect("timeout", Audio, "play", ["jupiter_thunder", -4.0, rand_range(0.85, 1.05)])
	# the generator, while joe's job is on
	if _gen_fan and is_instance_valid(_gen_fan):
		var running = mission_progress("generator") > 0.0 or (stage > 2 and stage < 100) or stage >= 102
		_gen_fan.rotation.z += delta * (18.0 if running else 0.3)
		if _gen_lamp:
			_gen_lamp.light_energy = 1.6 if running else 0.0
	# the case pings until somebody takes it
	if stage == 4 and _case and _case.visible:
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.6
			Audio.play_at("blackbox_ping", _case.global_transform.origin, world, 0.0, 1.0, 45.0)


func _unbolt() -> void:
	if _jsun:
		_jsun.light_energy = 0.9


func _teleport() -> void:
	var p = player()
	p.global_transform.origin = _deck(ARRIVE, 0.4) + Vector3(rand_range(-0.6, 0.6), 0, rand_range(-0.6, 0.6))
	p.velocity = Vector3.ZERO
	var to = _deck(Vector2.ZERO) - p.global_transform.origin
	p.set_look(atan2(-to.x, -to.z), 0.0)
	world.flash(1.0)
	p.add_trauma(0.5)
	Audio.play("teleport", -2.0)
	_place_look()


## The mechanism's briefing (every machine, the room's subtitles for whoever is in it).
func _brief_step(delta: float) -> void:
	if _brief_t < 0.0 or khaby == null or not is_instance_valid(khaby):
		return
	_brief_t += delta
	khaby.calm = 1.0
	while _brief_line + 1 < KL4.LINES.size() and _brief_t >= KL4.LINES[_brief_line + 1][0]:
		_brief_line += 1
		var ln = KL4.LINES[_brief_line]
		khaby.talk = ln[5]
		khaby.presenting = 1.0
		if not world.headless:
			Audio.play_at(ln[2], khaby.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 40.0)
			if _where == "room" and here():
				world.hud.cine_line("the mechanism", ln[1])
	if _brief_line >= 0:
		var ln = KL4.LINES[_brief_line]
		match ln[3]:
			"up":
				khaby.gaze_at = khaby.global_transform.origin + Vector3(0, 6, 0)
			"plate":
				khaby.gaze_at = _plate_pos() + Vector3(0, 0.5, 0)
			"around":
				khaby.gaze_at = khaby.global_transform.origin + Vector3(sin(_brief_t), 1.6, cos(_brief_t)) * 3.0
			_:
				khaby.gaze_at = player().eye_pos() if player() else khaby.global_transform.origin + Vector3(-3, 1.6, 0)
		if _brief_t > ln[0] + ln[5] + 0.4 and _where == "room" and here():
			world.hud.cine_line("", "")
	if _brief_t > KL4.TALK_END + 1.0:
		_brief_t = -2.0
		khaby.calm = 0.0
		khaby.presenting = 0.0
		if _where == "room" and here():
			world.hud.cine_line("", "")
			world.hud.subtitle("stand on the plate.", 3.0)


## The radio: the current line at the bottom of the screen, for whoever is up there.
func _radio_step() -> void:
	if _lines.empty():
		if _line_on >= 0:
			_line_on = -1
			if world.hud:
				world.hud.cine_line("", "")
		return
	var now = OS.get_ticks_msec()
	var ln = _lines[0]
	if now >= ln[0] + int(ln[3] * 1000.0):
		_lines.pop_front()
		_line_on = -1
		if world.hud:
			world.hud.cine_line("", "")
		return
	if now >= ln[0] and _line_on != ln[0]:
		_line_on = ln[0]
		for c in crew:
			if is_instance_valid(c) and c.crew_name == ln[1]:
				c.talking = ln[3]
		if _where == "jupiter" and here() and world.hud:
			world.hud.cine_line(ln[1], ln[2])
			Audio.play("radio_static", -16.0, 1.3)
