extends LevelBase
const Skins = preload("res://scripts/skins.gd")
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
const KL4X := preload("res://scripts/khaby_lines4x.gd")
const KeyscientModel := preload("res://scripts/keyscient_model.gd")
const Ragdoll := preload("res://scripts/ragdoll.gd")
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
const LOCKER = Vector2(11.4, 8.6)      # the lander's emergency kit (caseoh's rifle)
const KB_AT = Vector2(-24.5, -23.5)    # where the mechanism stands when it comes up to cover you
const CRASH = Vector2(23, 23)
const KEY_SPOTS = [Vector2(2, -2), Vector2(10, -8), Vector2(-6, 8), Vector2(22, 2), Vector2(-14, 3), Vector2(6, 22), Vector2(-4, 24), Vector2(24, -24)]
const CRATES = [[Vector2(-4, -16), 0.3], [Vector2(6, -4), 1.2], [Vector2(-10, 4), 0.0], [Vector2(0, 14), 0.8], [Vector2(-23, 6), 1.57], [Vector2(12, -24), 0.2]]
const CREW = [
	["kaseoh", Color(1.0, 0.78, 0.25), Vector2(-13, -15)],
	["forrest waldren", Color(0.35, 0.8, 1.0), Vector2(16, -15)],
	["joe bartolozzo", Color(0.55, 1.0, 0.5), Vector2(-16, 12)],
	["darren watkens jr.", Color(1.0, 0.45, 0.4), Vector2(19.5, 6)],
	["mateo o algo", Color(0.85, 0.6, 1.0), Vector2(-12, -4)],
]
# who says what, and when: the intro, then for each stage what they ask and what they say when
# it is done (the last thing three of them ever say)
const INTRO = [
	["kaseoh", "whoa. WHOA. where did you come from? you just... showed up. out of nothing."],
	["kaseoh", "hush? never heard of it. what year do you think it is? it's 2011. we landed three days ago."],
	["kaseoh", "wait. you're from after this. aren't you. okay. don't tell me how it ends."],
	["kaseoh", "since we landed: those things. the keys. they only move when nobody's looking. we take turns watching."],
	["kaseoh", "you came to help? then help. everybody's got a job. forrest first."],
]
const ASK = {
	1: [["forrest waldren", "comms are dead. three relays at the foot of the antenna. switch them on and we can call earth."]],
	2: [["joe bartolozzo", "the generator keeps dying. somebody has to hold the breaker while it spins up. ten seconds. don't let them near you."]],
	3: [["darren watkens jr.", "i'm not flying anything blind. get me a clear photo of one of those things. close. a good one."]],
	4: [["mateo o algo", "my sample case is at the crash site, out on the edge. everything we learned is in it. bring it back to me."], ["mateo o algo", "careful. the railing is gone out there."]],
	5: [["kaseoh", "go! get to the robot! i've got your backs!"]],
	6: [["the mechanism", "when it blinks, take its picture. when it looks at you, look away."], ["kaseoh", "what IS that thing?! i'll keep the little ones off you!"]],
}
const DONE = {
	1: [["forrest waldren", "signal! we have a signal! earth, this is forrest waldren, we are—"]],
	2: [["joe bartolozzo", "it's running. it's actually running! okay. okay. we're gonna make it."]],
	3: [["darren watkens jr.", "that's not a key. that has a face. why does it have a face?"]],
	4: [],          # (mateo's last words are a scene of their own: MATEO_SCENE)
	5: [],          # (the goodbye is a scene: GOODBYE)
	6: [],          # (and so is the end of it: FINALE)
}
const MISSION = {
	1: ["relays", "forrest: switch on the 3 relays at the antenna", 3, "count"],
	2: ["generator", "joe: hold the generator's breaker", 10, "secs"],
	3: ["photo", "darren: a clear photo of a key, 70+", 70, "best"],
	4: ["sample", "mateo: bring his sample case back to him (crash site)", 1, ""],
	5: ["pad", "get to the mechanism (the arrival pad)", 1, ""],
	6: ["keyscient", "the keyscient: photograph its face while its eyes are shut", 1, ""],
}
# mateo's scene: he kneels by his case and tells you what the keys are. Each time the camera cuts,
# the keys stand a little closer (they only move when nobody looks). Then the lights go out.
# [seconds into the scene, who, line, seconds on screen]
const MATEO_SCENE = [
	[0.8, "mateo o algo", "you brought it back. you actually brought it back.", 3.0],
	[4.0, "mateo o algo", "look. this is what we found.", 3.4],
	[7.8, "mateo o algo", "they're a map. every key opens a planet. jupiter was the first door.", 3.7],
	[11.6, "mateo o algo", "earth is next. there's already a way down: under an office, behind a door that answers when you shout.", 3.8],
	[15.5, "mateo o algo", "you came from after. so you know how this ends for me.", 3.0],
	[18.6, "mateo o algo", "don't say it. it's okay. it's okay.", 2.8],
	[22.0, "mateo o algo", "give kaseoh my notes. and the photo. all five of us, the day we launched.", 3.7],
	[25.8, "mateo o algo", "and if you ever see my mom... tell her jupiter was beautiful. it really is. look at it.", 3.9],
	[30.0, "mateo o algo", "kaseoh, tell them i'm sor—", 2.2],
	[36.0, "kaseoh", "mateo?", 1.8],
	[38.0, "kaseoh", "mateo. answer me. MATEO.", 2.6],
	[43.6, "kaseoh", "no. no no no.", 2.0],
	[46.0, "kaseoh", "...he was the smart one. he was always the smart one.", 3.0],
	[49.2, "kaseoh", "they don't get anybody else. not one more.", 2.8],
	[54.4, "kaseoh", "the lander's emergency kit. 2011 issue. never thought we'd need it.", 3.0],
	[57.6, "kaseoh", "GET AWAY FROM THEM!", 2.2],
	[62.4, "the mechanism", "i'm here. go. i'll cover you. it's that simple.", 3.3],
	[64.6, "kaseoh", "the robot?! okay. go! get to it! i've got your backs!", 2.4],
]
# caseoh stays. at the pad: the mechanism, then him at the lander, then the door that won't open
const GOODBYE = [
	[0.6, "the mechanism", "it is time. stand close.", 2.2],
	[5.4, "kaseoh", "you made it. good.", 1.8],
	[7.2, "kaseoh", "i'm staying. somebody has to hold them off, and this is my year. not yours.", 3.0],
	[10.2, "kaseoh", "tell them we were here. all five of us. ...now go.", 2.6],
	[13.0, "the mechanism", "no. no. something is holding the door.", 2.4],
]
const FINALE = [
	[5.8, "the mechanism", "now. go home. it's that simple.", 2.6],
	[7.6, "kaseoh", "go! GO!", 1.8],
]
const MATEO_RINGS = [[15.0, 10.0], [21.5, 6.5], [29.5, 3.6]]   # [when, how close the keys stand]
const MATEO_TAKEN = 32.2
const STAND_ARMED = 54.0           # the server hands caseoh the rifle (he is at the lander)
const STAND_KBLAME = 61.5          # the mechanism comes up through its plate
const MATEO_END = 66.5             # mateo's scene and caseoh's stand, end to end
const GOODBYE_LEN = 14.5
const INTRO_LEN = 15.0             # the keyscient's entrance
const FINALE_LEN = 10.0
# the keyscient: where it stands (from the deck's middle: x, height, z) as it gets closer, how
# long its eyes stay open and shut, how often it attacks, how fast it learns a face that looks back
const BOSS_AT = [Vector3(50, 25, -6), Vector3(46, 23, -5), Vector3(42, 21, -3)]
const BOSS_SCALE = 1.55
const BOSS_OPEN = [6.0, 5.0, 4.2]
const BOSS_SHUT = [2.8, 2.4, 2.0]
const BOSS_ATTACK = [7.0, 5.8, 4.8]
const MATCH_RATE = [40.0, 52.0, 66.0]
const BOSS_HP = 160.0
const ARRIVAL_LEN = 15.5           # the arrival scene (each operative's first time up there)
const INTRO_DELAY = 8.6            # caseoh sees you in the middle of it
const KEYS_AWAKE = [0, 2, 3, 4, 5, 8, 4]  # keys hunting during each stage
const RETRIES = 3                      # hush sends you back up this many times per job
const ROOM_ENV = {
	"bg": Color(0.02, 0.02, 0.02), "ambient": Color(0.95, 0.97, 1.0), "ambient_energy": 0.55,
	"fog_color": Color(0.05, 0.05, 0.06), "fog_begin": 12.0, "fog_end": 45.0, "fog_curve": 1.0,
	"tint": Vector3(1.0, 1.0, 1.02), "contrast": 1.05, "saturation": 0.95,
}
const ROOM_ENV_DARK = {
	"bg": Color(0, 0, 0), "ambient": Color(0.8, 0.88, 1.0), "ambient_energy": 0.07,      # LevelBase.DARK_AMBIENT
	"fog_color": Color(0, 0, 0), "fog_begin": 10.0, "fog_end": 40.0, "fog_curve": 1.0,
	"tint": Vector3(1.0, 1.0, 1.02), "contrast": 1.08, "saturation": 0.95,
}
# the night side: no sun, the cloud tops a dim brown far below, lightning now and then
const JUPITER_ENV_DARK = {
	"sky": "res://textures/sky_jupiter_night.png", "sky_contribution": 0.0,
	"ambient": Color(1.0, 0.85, 0.7), "ambient_energy": 0.084,       # LevelBase.DARK_AMBIENT * 1.2
	"fog_color": Color(0.012, 0.008, 0.005), "fog_begin": 30.0, "fog_end": 300.0, "fog_curve": 1.4,
	"tint": Vector3(1.03, 1.0, 0.95), "contrast": 1.1, "saturation": 1.05,
}
const JUPITER_ENV = {
	"sky": "res://textures/sky_jupiter.png", "sky_contribution": 0.65,
	"ambient": Color(1.0, 0.88, 0.76), "ambient_energy": 0.72,
	"fog_color": Color(0.84, 0.62, 0.42), "fog_begin": 45.0, "fog_end": 380.0, "fog_curve": 1.4,
	"fog_sun_color": Color(1.0, 0.84, 0.62), "fog_sun_amount": 0.4,
	"tint": Vector3(1.03, 1.0, 0.95), "contrast": 1.1, "saturation": 1.05,
}

var khaby
var crew = []
var keys = []
var stage = -1                 # -1 nobody up there yet · 0 intro · 1..5 a job · 6 the keyscient · 7 home
var deck_y = 0.0
var _room_z = 0.0
var _queue = []                # server: [seconds, type, args]
var _relays = {}
var _gen = 0.0
var _case_follow = -1          # every machine: the other operative carrying the case (it follows)
var _brief_t = -1.0            # every machine: seconds into the mechanism's briefing
var _brief_line = -1
var _lines = []                # every machine: radio lines to show [start ms, who, text, seconds]
var _line_on = -1
var _where = ""                # the local operative: "room" / "jupiter"
var _jsun: DirectionalLight
var _jfill: DirectionalLight
var _lamp_m: Material
var _lamps = []
var _blackout = 0.0
var _bolt_t = 12.0
var _relay_nodes = []
var _gen_lamp: OmniLight
var _cloud_m: ShaderMaterial
var _bolting = false
var _gen_fan: Spatial
var _case: Spatial
var _ping_t = 0.0
var _reinf = RETRIES
var _holding = false
var _resume = 0                # server: the job a team sent back starts again at (the checkpoint)
var _case_by = -1              # server: who carries mateo's case (-1: it lies at _case_at)
var _case_at = Vector3.ZERO
var _case_last = Vector3.ZERO
var _case_it                   # its "take" prompt
var _case_lid: Spatial
var _cam: Camera               # the cutscene camera (this machine)
var _scene = ""                # "" · "arrival" · "mateo"
var _scene_t = 0.0
var _scene_cap = -1
var _seen_arrival = false
var _mateo_at = Vector3.ZERO   # where mateo kneels, and which way (toward whoever brought the case)
var _mateo_dir = Vector3.FORWARD
var _beam: MeshInstance        # the arrival pad's column of light
var _photo: MeshInstance       # the polaroid in mateo's case
var _side = 1.0                # which side of mateo the camera has room on
var _clock = 0.0               # this machine's game time (the radio runs on it)
var _out_dir = Vector3.FORWARD # from mateo: the clearest view out over the clouds
var kblame                     # the mechanism, up on the deck at the end (hidden until then)
var _actor                     # caseoh, for the scenes (this machine only)
var _actor_k = Vector3.ZERO    # where he kneels by mateo
var _locker_door: Spatial
var _body                      # mateo's body (a ragdoll, every machine its own)
var _shoot_t = 2.0             # server: caseoh's next shot
var _pulse_t = 3.0             # server: the mechanism's next push
# the keyscient (every machine keeps the same state from the events; the server decides)
var _boss: Spatial
var _b_state = "under"         # under · rising · up · dying
var _b_since = 0.0
var _b_phase = 1
var _b_open = false
var _b_target = -1
var _b_hp = BOSS_HP
var _b_hp_max = BOSS_HP
var _b_t = 0.0                 # server: into the current blink state
var _b_next = 4.0              # server: next attack
var _b_turn = -100.0
var _b_pos = Vector3.ZERO
var _bcast_until = -100.0
var _match = 0.0               # this machine: how well it knows your face (0..100)
var _watched_me = false
var _regen_wait = 0.0
var _teeth = []
var _warns = []
var _ring_shader: Shader
var _fx = []                   # short-lived things to free: [node, until]
var _ui: CanvasLayer
var _ui_ts: Label
var _ui_match: Label
var _ui_bar: ColorRect
var _ui_warn: Label
var _ui_card: TextureRect
var _ui_flash: TextureRect
var _flash_t = 20.0
var _boss_shown = false
var _dt = 0.0
var _actor_start = Vector3.ZERO
var _said = {}                 # (scene sounds already played)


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
	_case_at = _case_home()
	# a team sent back here (or picking an unfinished run up) starts again at the job it was on
	if world.start_sector == index:
		if Net.active():
			if Net.is_server():
				_resume = int(Net.cp_part)
		elif Game.checkpoint == index:
			_resume = Game.checkpoint_part
	_resume = int(clamp(_resume, 0, 5))
	if _resume == 1:
		_resume = 0                # (the first job: just play the whole thing again)
	torch_world = true             # (all of it is ordinary lit materials: the torch's real light)
	torch_gain = 0.42              # (white walls a metre away: the real light is much harsher)
	env(ROOM_ENV if not dark else ROOM_ENV_DARK)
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
	# the mechanism's double on the deck (it comes up at the end), the keyscient under the clouds
	kblame = enemy(KhabyAI, "khaby", _deck(KB_AT), false)
	var to_mid = _deck(Vector2.ZERO) - _deck(KB_AT)
	kblame.rotation.y = atan2(-to_mid.x, -to_mid.z)
	kblame.visible = false
	kblame.pinned = true               # (it never moves, and must not fall while it has no body)
	_solid(kblame, false)
	if not world.headless:
		_boss = KeyscientModel.build()
		geo.add_child(_boss)
		_boss.set_meta("height", 14.0 * BOSS_SCALE)
		_boss.add_to_group("photographable")
		_b_pos = _boss_target_pos()
		_boss_place(0.0)
	# the keys: statues until the crew starts losing people
	for p in KEY_SPOTS:
		var k = enemy(KeysAI, "keys", _deck(p) + Vector3(0, 0.05, 0))
		k.dormant = 1e9
		k.reach_y = 30.0           # (nobody down in the relay room is theirs)
		keys.append(k)
	ending_text = "the mechanism pulled you back out of 2011.\nkaseoh stayed on jupiter, by the lander, with the emergency rifle,\nholding the door for you. forrest, joe, darren and mateo never left.\n\nthe keyscient went back down into the clouds. it is still learning faces.\nmateo's notes say earth is next.\n\n(a fan parody of the 2011 jupiter incident meme.\nall characters are fictional.)"
	epilogue = true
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
		if dark:
			# dead: grey panels, a crack in one of them
			Models.part(geo, Models.box(Vector3(1.2, 0.04, 0.6)), Mats.std(Color(0.5, 0.52, 0.55), 0.4), Vector3(origin.x + 7.0, ROOM_H - 0.02, _room_z + dz))
			continue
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
	var plate = Mats.std(Color(0.86, 0.86, 0.88), 0.55, 0.4)
	if show:
		metal.albedo_texture = Mats.noise_tex()
		metal.uv1_triplanar = true
		metal.uv1_scale = Vector3.ONE / 9.0
		plate.albedo_texture = load("res://textures/deck_plate.png")
		plate.uv1_triplanar = true
		plate.uv1_scale = Vector3.ONE / 3.0       # 512 px = 3 m: two welded panels each way
	Geo.solid(geo, Vector3(DECK, 1.2, DECK), c + Vector3(0, -0.6, 0), plate, null, show)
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
					if k % 3 == 1:
						# a work lamp on every third post: warm points along the edge of the deck
						Models.part(geo, Models.box(Vector3(0.16, 0.1, 0.16)), _rail_lamp_mat(), _deck(pp, 1.25))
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


func _rail_lamp_mat() -> Material:
	if _lamp_m == null:
		_lamp_m = Mats.glow(Color(1.0, 0.74, 0.4), 2.2)
	return _lamp_m


func _deck_visuals(metal: Material, rail_m: Material) -> void:
	var white = Mats.std(Color(0.88, 0.87, 0.84), 0.55, 0.2)
	var dark_m = Mats.std(Color(0.12, 0.11, 0.1), 0.7, 0.3)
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
	Models.part(geo, Models.box(Vector3(1.4, 2.1, 0.4)), dark_m, _deck(HAB + Vector2(2.6, 3.6), 1.05), Vector3(0, -35, 0))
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
		var box = Models.part(geo, Models.box(Vector3(0.6, 1.2, 0.4)), dark_m, rp)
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
		Models.part(_gen_fan, Models.box(Vector3(0.12, 1.4, 0.04)), dark_m, Vector3.ZERO, Vector3(0, 0, k * 45))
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
	# the lander's emergency kit: an orange locker on legs, its door on a hinge
	var lk = _deck(LOCKER)
	Models.part(geo, Models.box(Vector3(0.9, 1.3, 0.5)), orange, lk + Vector3(0, 0.95, 0))
	Models.part(geo, Models.box(Vector3(0.06, 0.3, 0.06)), dark_m, lk + Vector3(-0.38, 0.15, 0.2))
	Models.part(geo, Models.box(Vector3(0.06, 0.3, 0.06)), dark_m, lk + Vector3(0.38, 0.15, 0.2))
	_locker_door = Models.pivot(geo, "locker_door", lk + Vector3(-0.45, 0.95, -0.26))
	Models.part(_locker_door, Models.box(Vector3(0.88, 1.26, 0.04)), Mats.std(Color(0.85, 0.36, 0.06), 0.5), Vector3(0.45, 0, 0))
	Geo.label3d(_locker_door, "emergency · 2011", Vector3(0.45, 0.3, -0.03), 30, Color(0.1, 0.1, 0.1), PI)
	# crates
	for cr in CRATES:
		var box = Models.part(geo, Models.box(Vector3(2.6, 2.6, 6.0)), Mats.std(Color(0.55, 0.32, 0.12) if cr[1] > 1.0 else Color(0.3, 0.33, 0.36), 0.7, 0.3), _deck(cr[0], 1.3))
		box.rotation.y = cr[1]
	# the crash site: torn panels, the case
	for k in 5:
		var p = CRASH + Vector2(-3 + k * 1.4, -2 + (k % 2) * 2.5)
		var pnl = Models.part(geo, Models.box(Vector3(1.8, 0.06, 1.2)), burnt, _deck(p, 0.3))
		pnl.rotation = Vector3(0.4 * (k - 2), k * 0.9, 0.3)
	_build_case(orange)
	# where the plate drops you
	var ap = _deck(ARRIVE)
	var ring = Mats.glow(Color(0.55, 0.85, 1.0), 2.5)
	ring.flags_unshaded = true
	Models.part(geo, Models.torus(PLATE_R - 0.12, PLATE_R - 0.02, 48, 8), ring, ap + Vector3(0, 0.04, 0))
	var bm = SpatialMaterial.new()
	bm.flags_unshaded = true
	bm.flags_transparent = true
	bm.params_blend_mode = SpatialMaterial.BLEND_MODE_ADD
	bm.params_cull_mode = SpatialMaterial.CULL_DISABLED
	bm.albedo_color = Color(0.55, 0.85, 1.0, 0.0)
	_beam = Models.part(geo, Models.cyl(0.9, 1.1, 4.0, 24, 1), bm, ap + Vector3(0, 2.0, 0))
	_beam.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	# deck lamps, warm
	var bulb = Mats.glow(Color(1.0, 0.85, 0.6), 3.0)
	bulb.flags_unshaded = true
	for p in [Vector2(-25, -25), Vector2(20, -20), Vector2(-20, 20), Vector2(20, 20), Vector2(0, 0), Vector2(-4, -24)]:
		Models.part(geo, Models.cyl(0.08, 0.1, 3.2, 8, 1), rail_m, _deck(p, 1.6))
		if dark:
			# blown: a black bulb on a post
			Models.part(geo, Models.sphere(0.16, -1.0, 12, 6), Mats.std(Color(0.06, 0.05, 0.04), 0.3), _deck(p, 3.28))
			continue
		var lamp = Geo.omni(geo, _deck(p, 3.4), Color(1.0, 0.82, 0.55), 1.2, 13.0)
		lamp.add_to_group("lamp")          # (weak PCs keep only the nearest few on)
		_lamps.append(lamp)
		Models.part(geo, Models.sphere(0.16, -1.0, 12, 6), bulb, _deck(p, 3.28))
	# the far sun (only lights anything while you are up there)
	_jsun = DirectionalLight.new()
	_jsun.light_color = Color(1.0, 0.86, 0.68)
	_jsun.light_energy = 1.2
	_jsun.shadow_enabled = int(Game.settings.gfx) >= 2
	geo.add_child(_jsun)
	_jsun.rotation_degrees = Vector3(-40, 140, 0)
	_jsun.visible = false
	# the cold side: what the sky gives back, opposite the sun (no shadow, just shape)
	_jfill = DirectionalLight.new()
	_jfill.light_color = Color(0.62, 0.72, 0.95)
	_jfill.light_energy = 0.32
	_jfill.light_specular = 0.2
	geo.add_child(_jfill)
	_jfill.rotation_degrees = Vector3(-25, -40, 0)
	_jfill.visible = false
	# the cloud deck far below, drifting
	var cm = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D clouds : hint_albedo;
uniform float dim = 1.0;
varying vec3 wp;
void vertex() { wp = (WORLD_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wp.xz / 420.0 + vec2(TIME * 0.004, TIME * 0.0012);
	vec3 a = texture(clouds, uv).rgb;
	vec3 b = texture(clouds, uv * 2.7 + vec2(0.3, TIME * 0.003)).rgb;
	ALBEDO = mix(a, b, 0.35) * 0.95 * dim;
}
"""
	cm.shader = sh
	cm.set_shader_param("clouds", load("res://textures/clouds_jupiter.png"))
	cm.set_shader_param("dim", 1.0 if not dark else 0.09)
	_cloud_m = cm
	var pm = PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	var cloud = MeshInstance.new()
	cloud.mesh = pm
	cloud.material_override = cm
	cloud.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	geo.add_child(cloud)
	cloud.global_transform.origin = Vector3(_deck(Vector2.ZERO).x, deck_y - 45.0, _deck(Vector2.ZERO).z)
	Models.set_layers(geo, 1 | Geo.VIS_ACTOR)


## Mateo's sample case: an orange box, a lid on a hinge, his notebook and a photo inside.
func _build_case(orange: Material) -> void:
	_case = Spatial.new()
	geo.add_child(_case)
	_case.global_transform.origin = _case_home()
	Models.part(_case, Models.box(Vector3(0.7, 0.2, 0.45)), orange, Vector3(0, -0.1, 0))
	_case_lid = Models.pivot(_case, "lid", Vector3(0, 0, 0.225))
	Models.part(_case_lid, Models.box(Vector3(0.7, 0.2, 0.45)), orange, Vector3(0, 0.1, -0.225))
	var cl = Mats.glow(Color(1.0, 0.9, 0.5), 3.0)
	cl.flags_unshaded = true
	Models.part(_case_lid, Models.sphere(0.06), cl, Vector3(0, 0.22, -0.3))
	var inside = Mats.std(Color(0.12, 0.12, 0.13), 0.9)
	Models.part(_case, Models.box(Vector3(0.66, 0.01, 0.41)), inside, Vector3(0, 0.0, 0))
	for t in [["res://textures/mateo_notes.png", Vector2(0.6, 0.38), Vector3(0, 0.008, 0), 0.0], ["res://textures/crew_photo.png", Vector2(0.15, 0.176), Vector3(0.19, 0.014, -0.04), 12.0]]:
		var qm = QuadMesh.new()
		qm.size = t[1]
		var m = SpatialMaterial.new()
		m.albedo_texture = load(t[0])
		m.roughness = 1.0
		m.flags_vertex_lighting = Mats.potato()
		var q = Models.part(_case, qm, m, t[2], Vector3(-90, 180 + t[3], 0))
		if t[1].x < 0.3:
			_photo = q
	Models.set_layers(_case, 1 | Geo.VIS_ACTOR)
	if player():
		_case_it = Interactable.make(_case, _case.global_transform.origin + Vector3(0, 0.3, 0), 0.8, "take mateo's sample case", self, "_use_case", [], false)


func _case_home() -> Vector3:
	return _deck(CRASH + Vector2(1.5, 1.5), 0.2)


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
	return stage < 7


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
	_amb_boss = false
	if w == "jupiter":
		world.override_env(JUPITER_ENV if not dark else JUPITER_ENV_DARK, 0.5)
		ambient("amb_jupiter", -3.0, "", -30.0)
		Audio.set_reverb(0.3, 0.08)
		player().step_sound = "step_concrete"
		world.set_dust(0)
		if _jsun:
			_jsun.visible = not dark
			_jfill.visible = not dark
	else:
		world.override_env(ROOM_ENV if not dark else ROOM_ENV_DARK, 0.3)
		ambient("amb_cold", -12.0, "", -30.0)
		Audio.set_reverb(0.35, 0.18)
		player().step_sound = "step_concrete"
		if _jsun:
			_jsun.visible = false
			_jfill.visible = false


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
		if _resume >= 2:
			_emit("resume", [_resume])
			_queue.append([1.5, "stage", [_resume]])
		else:
			_queue.append([INTRO_DELAY, "intro", []])
			_queue.append([INTRO_DELAY + _say_len(INTRO) + 0.6, "stage", [1]])
	# mateo's case goes where its carrier goes; dropped where they fell; to mateo, and it is done
	if stage == 4 and not _done(4) and _case_by >= 0:
		var t = world.target_by_id(_case_by, index)
		if t == null or t.pos.y < deck_y - 3.0:
			var at = _case_last
			var c = _deck(Vector2.ZERO)
			if at.y < deck_y - 3.0 or abs(at.x - c.x) > DECK * 0.5 - 1.0 or abs(at.z - c.z) > DECK * 0.5 - 1.0:
				at = _case_home()
			_case_by = -1
			_case_at = Vector3(at.x, deck_y + 0.2, at.z)
			_emit("case", [-1, _case_at.x, _case_at.y, _case_at.z])
		else:
			_case_last = t.pos
			if crew.size() > 4 and is_instance_valid(crew[4]) and _flat(t.pos, crew[4].global_transform.origin) < 3.2:
				mission_set("sample", 1, _case_by)
	if stage >= 1 and stage <= 6 and _done(stage):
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
	# caseoh shoots the keys off you, the mechanism pushes them back from the pad
	if stage == 5 or stage == 6:
		_shoot_t -= delta
		if _shoot_t <= 0.0:
			_shoot_t = 1.25
			_caseoh_shoot(up)
		_pulse_t -= delta
		if _pulse_t <= 0.0:
			_pulse_t = 3.4
			_kblame_pulse()
	# get to the mechanism
	if stage == 5 and not _done(5):
		for t in up:
			if _flat(t.pos, _deck(KB_AT)) < 4.2:
				mission_set("pad", 1, t.id)
				break
	if stage == 6 and _b_hp > 0.0:
		_boss_brain(delta, up)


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
			if k == 6:
				_b_t = 0.0
				_b_next = 3.0
				var n = Net.round_ids().size() if Net.active() else 1
				_b_hp_max = BOSS_HP * (1.0 + 0.6 * max(0, n - 1))
				_b_hp = _b_hp_max
				_emit("bhp", [_b_hp, _b_hp_max, -1, 0.0, 0])
		"keyscient":
			for kk in keys:
				kk.dormant = 1e9
		"armed":
			# caseoh at the lander's emergency kit, the rifle in his hands; he stays there
			if is_instance_valid(crew[0]):
				var c = crew[0]
				c.follow = false
				c.global_transform.origin = _locker_stand()
				c.post = _locker_stand()
				c.set_armed(true)
		"taken":
			var k: int = args[1]
			if k == 4:
				_queue.append([0.4, "kring", [-1.0]])          # in the dark, they go back
				_queue.append([STAND_ARMED - MATEO_TAKEN, "armed", []])
				_queue.append([STAND_KBLAME - MATEO_TAKEN, "kblame", []])
				_queue.append([MATEO_END - MATEO_TAKEN, "stage", [5]])
			else:
				_queue.append([4.0, "stage", [k + 1]])


func _done(k: int) -> bool:
	var i = _mission_index(MISSION[k][0])
	return i >= 0 and missions[i].done


## Server: a job is finished: they say their piece, then the keys come (or, the last one, home).
func _check(k: int) -> void:
	if not _done(k) or stage != k:
		return
	stage = k + 100            # (busy: no job until the next one starts)
	if k == 4:
		# mateo's scene: the keys stand still for it (all of them), and close in at every cut
		var by = world.target_by_id(_case_by, index)
		var at = by.pos if by else crew[4].global_transform.origin + Vector3(0, 0, -2)
		for kk in keys:
			kk.dormant = 1e9
		_emit("done", [4, at.x, at.z])
		for r in MATEO_RINGS:
			_queue.append([r[0], "kring", [r[1]]])
		_queue.append([MATEO_TAKEN, "taken", [4, 4]])
		return
	if k == 5:
		# the goodbye at the pad; then the door will not open, and the keyscient comes up
		for kk in keys:
			kk.dormant = 1e9
		_revive_all()          # nobody is left behind: the fallen come back to the relay room
		_emit("done", [5])
		_queue.append([GOODBYE_LEN, "keyscient", []])
		_queue.append([GOODBYE_LEN + INTRO_LEN, "stage", [6]])
		return
	if k == 6:
		stage = 7
		for kk in keys:
			kk.dormant = 1e9
		_revive_all()
		_emit("done", [6])
		_queue.append([FINALE_LEN, "home", []])
		return
	_emit("done", [k])
	var wait = _say_len(DONE[k]) + 0.3
	# crew k asked for job k: and the keys take whoever asked
	_queue.append([wait, "taken", [k, k]])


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
			if stage != 4 or _case_by >= 0 or t == null or _flat(t.pos, _case_at) > 3.6 or abs(t.pos.y - _case_at.y) > 3.0:
				return
			_case_by = pid
			_case_last = t.pos
			_emit("case", [pid, _case_at.x, _case_at.y, _case_at.z])
		"photo":
			if stage == 6 and not args.empty() and str(args[0]) == "keyscient":
				_boss_photo(pid, float(args[1]) if args.size() > 1 else 0.0)
				return
			if stage != 3 or args.empty() or str(args[0]) != "keys":
				return
			mission_set("photo", max(mission_progress("photo"), float(args[1]) if args.size() > 1 else 0.0), pid)
			_check(3)


## Server (Net._check_round_end): everybody is down. While a job is on, hush sends the whole team
## back to the relay room a few times (each job), and the crew waits for them.
func round_hold() -> bool:
	if stage < 0 or stage == 7 or _reinf <= 0 or _holding:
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
	if stage >= 0 and stage != 7 and _reinf > 0:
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
			Game.reached_part(index, k)
			if Net.active() and Net.is_server():
				Net.cp_part = k
			if k == 6 and _b_state != "up":
				_b_state = "up"
				_b_since = _clock
			if k == 6:
				_b_hp = _b_hp_max
				if is_instance_valid(kblame) and not world.headless:
					Audio.play_at(KL4X.X[3][1], kblame.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 60.0)
			var m = MISSION[k]
			add_mission(m[0], m[1], m[2], m[3])
			world.missions_changed(self)
			_radio(ASK[k])
			if _where == "jupiter":
				Audio.play("ding", -6.0, 0.9)
		"done":
			match int(args[0]):
				4:
					_mateo_scene(Vector3(args[1], deck_y, args[2]))
				5:
					_goodbye_scene()
				6:
					_finale_scene()
				_:
					_radio(DONE[args[0]])
		"armed":
			if is_instance_valid(crew[0]):
				crew[0].set_armed(true)
			if is_instance_valid(_locker_door):
				_locker_door.rotation.y = -1.9
		"kblame":
			_kblame_arrives()
		"shot":
			_shot_fx(int(args[0]))
		"kpulse":
			_pulse_fx()
		"keyscient":
			_intro_scene()
		"eyes":
			_b_open = bool(args[0])
			_b_target = int(args[1])
			_watched_me = false
			if not _b_open:
				_b_shut_n += 1
		"teeth":
			var tel = float(args[0])
			for i in range(1, args.size() - 1, 2):
				_teeth_start(Vector3(args[i], deck_y, args[i + 1]), tel)
		"turn":
			_turn_start(float(args[0]))
		"bcast":
			_bcast_start(float(args[0]))
		"bhp":
			_b_hp = float(args[0])
			_b_hp_max = float(args[1])
			_boss_hit_fx(int(args[2]), float(args[3]), bool(args[4]))
		"bphase":
			_b_phase = int(args[0])
			if _where == "jupiter" and here():
				Audio.play("static_burst", -2.0, 0.8)
				world.hud.subtitle("it is coming closer." if _b_phase == 2 else "it is right over the deck now.", 3.0)
		"resume":
			_resume_at(int(args[0]))
		"case":
			_place_case(int(args[0]), Vector3(args[1], args[2], args[3]))
		"kring":
			_ring_keys(float(args[0]))
		"relay":
			var i: int = args[0]
			if i < _relay_nodes.size() and is_instance_valid(_relay_nodes[i]):
				var m: SpatialMaterial = _relay_nodes[i].material_override
				m.albedo_color = Color(0.3, 1.0, 0.4)
				m.emission = m.albedo_color
				Audio.play_at("nv_on", _relay_pos(i) + Vector3(0, 1, 0), world, 2.0, 0.8, 30.0)
		"taken":
			var who: int = args[0]
			if who == 4:
				_mateo_taken()
				return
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


## Lines at set times (a scene): [seconds from now, who, text, seconds on screen].
func _radio_at(list: Array) -> void:
	var t0 = int(_clock * 1000.0)
	for ln in list:
		_lines.append([t0 + int(ln[0] * 1000.0), ln[1], ln[2], ln[3]])
	_lines.sort_custom(self, "_by_start")


func _by_start(a, b) -> bool:
	return a[0] < b[0]


## Radio lines, one after another, for whoever is up on the platform.
func _radio(list: Array) -> void:
	var t = int(_clock * 1000.0)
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
	_clock += delta
	if world.player == null:
		return
	if _scene != "":
		_scene_step(delta)
	var h = here()
	if h:
		_place_look()
	_brief_step(delta)
	_radio_step()
	_boss_update(delta)
	_match_update(delta)
	_warns_update(delta)
	_teeth_update(delta)
	_fx_update()
	_ui_update(delta)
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
	var out = _blackout > 0.0
	if _jsun:
		_jsun.visible = (not out and not dark) or _bolting
		_jfill.visible = not out and not dark
	for l in _lamps:
		Geo.lamp_set_on(l, not out and randf() > 0.004)
	_bolt_t -= delta
	if _bolt_t <= 0.0:
		_bolt_t = rand_range(14.0, 30.0) if not dark else rand_range(8.0, 20.0)
		world.flash(0.25)
		Skins.storm_flash(self)        # the storm suits light up with the sky
		if _jsun:
			_jsun.light_energy = 2.4
			if dark and _where == "jupiter":
				# the only time you see the whole deck: a blink of lightning, then black again
				_bolting = true
				if _cloud_m:
					_cloud_m.set_shader_param("dim", 0.7)
			get_tree().create_timer(0.12 if not dark else 0.16).connect("timeout", self, "_unbolt")
		get_tree().create_timer(rand_range(0.6, 1.6)).connect("timeout", Audio, "play", ["jupiter_thunder", -4.0, rand_range(0.85, 1.05)])
	# the generator, while joe's job is on
	if _gen_fan and is_instance_valid(_gen_fan):
		var running = mission_progress("generator") > 0.0 or (stage > 2 and stage < 100) or stage >= 102
		_gen_fan.rotation.z += delta * (18.0 if running else 0.3)
		if _gen_lamp:
			_gen_lamp.light_energy = 1.6 if running else 0.0
	# the case pings until somebody takes it
	if _case_follow >= 0 and is_instance_valid(_case):
		var av = world.avatars.get(_case_follow)
		if av and is_instance_valid(av):
			_case.global_transform = Transform(Basis(Vector3.UP, av.yaw) * Basis(Vector3(0, 0, 0.1)), av.global_transform.origin + Basis(Vector3.UP, av.yaw).xform(Vector3(0.34, 0.92, -0.18)))
	if stage == 4 and _case and _case.visible and _case.get_parent() == geo and _case_follow < 0:
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.6
			Audio.play_at("blackbox_ping", _case.global_transform.origin, world, 0.0, 1.0, 45.0)


func _unbolt() -> void:
	if _jsun:
		_jsun.light_energy = 1.2
	_bolting = false
	if _cloud_m and dark:
		_cloud_m.set_shader_param("dim", 0.09)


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
	if not _seen_arrival and stage <= 0 and _resume == 0 and not world.headless:
		_seen_arrival = true
		_scene_start("arrival")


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
	var now = int(_clock * 1000.0)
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


# ------------------------------------------------------------------ the checkpoint
## Every machine: a team sent back comes up again on the job it was on. Whoever asked for the
## jobs before it is already gone (their helmets on the deck), those jobs are done.
func _resume_at(k: int) -> void:
	if _scene == "arrival":
		_scene_end()
	for j in range(1, k):
		var m = MISSION[j]
		if _mission_index(m[0]) < 0:
			add_mission(m[0], m[1], m[2], m[3])
			var i = _mission_index(m[0])
			missions[i].progress = m[2]
			missions[i].done = true
		if j < crew.size() and is_instance_valid(crew[j]):
			if j == 4:
				_mateo_at = crew[4].global_transform.origin
				_mateo_dir = Vector3(0, 0, 1)
				_mateo_aftermath()
			else:
				crew[j].take()
	if k > 1:
		for n in _relay_nodes:
			if is_instance_valid(n):
				var mat: SpatialMaterial = n.material_override
				mat.albedo_color = Color(0.3, 1.0, 0.4)
				mat.emission = mat.albedo_color
	if k >= 5:
		if is_instance_valid(crew[0]):
			if authority():
				crew[0].global_transform.origin = _locker_stand()
				crew[0].post = _locker_stand()
			crew[0].set_armed(true)
		if is_instance_valid(_locker_door):
			_locker_door.rotation.y = -1.9
		if is_instance_valid(kblame):
			kblame.visible = true
			_solid(kblame, true)
	if k >= 6:
		_b_state = "up"
		_b_since = _clock - 100.0
	world.missions_changed(self)
	if here() and world.hud:
		world.hud.subtitle("hush sent you back to jupiter.   the job you were on is still waiting.", 4.5)


# ------------------------------------------------------------------ mateo's case
## Every machine: somebody has the case (it goes with them) or it lies on the deck.
func _place_case(pid: int, at: Vector3, quiet := false) -> void:
	if not is_instance_valid(_case):
		return
	var me = Net.my_id() if Net.active() else 1
	var holder: Spatial = null
	var was_held = _case.get_parent() != geo or _case_follow >= 0
	_case_follow = -1
	_case.get_parent().remove_child(_case)
	if pid >= 0 and pid == me and world.player:
		# in your hand, at the bottom of the view
		holder = world.player.cam
		holder.add_child(_case)
		_case.transform = Transform(Basis(Vector3(0.25, -0.5, 0.08)).scaled(Vector3.ONE * 0.55), Vector3(0.3, -0.36, -0.62))
	else:
		geo.add_child(_case)
		_case.global_transform = Transform(Basis(), at)
		if pid >= 0:
			_case_follow = pid         # in someone else's hand: it follows them (see _process)
			holder = _case
	if _case_it and is_instance_valid(_case_it):
		_case_it.enabled = holder == null
		for c in _case_it.get_children():
			if c is CollisionShape:
				c.disabled = holder != null
	if quiet or not here() or world.hud == null:
		return
	if holder and pid == me:
		Audio.play("pickup", -3.0, 0.8)
		world.hud.subtitle("bring it to mateo.   don't look away from them.", 3.5)
	elif holder:
		world.hud.subtitle("%s has mateo's case." % Net.pname(pid), 2.5)
	elif was_held:
		world.hud.subtitle("mateo's case is lying on the deck.", 3.0)


## The keys stand in a ring around mateo (r < 0: back where they were). Every machine, the same.
func _ring_keys(r: float) -> void:
	var c = _mateo_at if _mateo_at != Vector3.ZERO else (crew[4].global_transform.origin if crew.size() > 4 else _deck(Vector2.ZERO))
	for i in keys.size():
		var k = keys[i]
		if not is_instance_valid(k):
			continue
		var p = _deck(KEY_SPOTS[i], 0.05)
		if r > 0.0:
			var a = i * TAU / keys.size() + 0.4
			p = Vector3.INF
			for rr in [r, r * 0.8, r * 1.25, r * 0.6]:
				var q = c + Vector3(cos(a), 0, sin(a)) * rr
				q.y = deck_y + 0.05
				if nav.is_open(q):
					p = q
					break
			if p == Vector3.INF:
				continue
		k.global_transform.origin = p
		k.velocity = Vector3.ZERO
		var to = c - p
		k.rotation.y = atan2(-to.x, -to.z)
		if k.puppet:
			k._net_pos = p
			k._net_vel = Vector3.ZERO
			k._net_yaw = k.rotation.y
	if r > 0.0 and _scene == "mateo":
		Audio.play("key_hop", -14.0, rand_range(0.7, 0.8))


# ------------------------------------------------------------------ the cutscenes
func _scene_start(sname: String) -> bool:
	if world.player == null or world.my_out or world.dying or world.completing or world.headless:
		return false
	if _scene != "":
		_scene_end()
	_scene = sname
	_scene_t = 0.0
	_scene_cap = -1
	_said = {}
	if _cam == null:
		_cam = Camera.new()
		world.add_child(_cam)
	_cam.fov = 52.0
	_cam.near = 0.04
	_cam.far = 900.0
	_cam.current = true
	world.cinematic(true)
	if world.hud.get("nv_root"):
		world.hud.nv_root.modulate.a = 0.0       # (a film, not the goggles)
	for c in crew:
		if is_instance_valid(c):
			c.show_tag(false)
	player().velocity = Vector3.ZERO
	return true


func _scene_end() -> void:
	if _scene == "":
		return
	_scene = ""
	if is_instance_valid(_beam):
		_beam.visible = false
	if world.player:
		world.player.cam.current = true
		world.cinematic(false)
	for c in crew:
		if is_instance_valid(c):
			c.show_tag(true)
	if crew.size() > 0 and is_instance_valid(crew[0]) and not crew[0].gone:
		crew[0].visible = true
		crew[0].wave = 0.0
	if _actor and is_instance_valid(_actor):
		_actor.queue_free()
	_actor = null
	if _ui and is_instance_valid(_ui):
		_ui_card.visible = false
		_ui_warn.text = ""
	_line_on = -1              # (a radio line still running shows again)


## One shot: the camera goes from a to b, looking from la to lb, eased over u (0..1).
func _shot(a: Vector3, b: Vector3, la: Vector3, lb: Vector3, u: float) -> void:
	var k = smoothstep(0.0, 1.0, clamp(u, 0.0, 1.0))
	var pos = a.linear_interpolate(b, k)
	var look = la.linear_interpolate(lb, k)
	# a hand on the camera: it breathes a little
	pos += Vector3(sin(_scene_t * 0.9) * 0.02, sin(_scene_t * 1.3) * 0.015, cos(_scene_t * 0.7) * 0.02)
	if (look - pos).length() < 0.01:
		look = pos + Vector3(0, 0, -1)
	if abs((look - pos).normalized().y) > 0.995:
		look += Vector3(0.01, 0, 0.01)
	_cam.look_at_from_position(pos, look, Vector3.UP)


func _scene_step(delta: float) -> void:
	if world.dying or world.my_out or world.completing or world.player == null:
		_scene_end()
		return
	_scene_t += delta
	_dt = delta
	match _scene:
		"arrival":
			_arrival_step()
		"mateo":
			_mateo_step()
		"goodbye":
			_goodbye_step()
		"intro":
			_intro_step()
		"finale":
			_finale_step()


## The first time up there: the platform in the clouds, the 2011 lander, caseoh turning round,
## the pad lighting up, and you.
func _arrival_step() -> void:
	var t = _scene_t
	var j = _deck(Vector2.ZERO)
	var a = _deck(ARRIVE)
	var c = crew[0].global_transform.origin if is_instance_valid(crew[0]) else _deck(CREW[0][2])
	if _scene_cap < 0:
		_scene_cap = 0
		Audio.play("jupiter_arrival", -3.0)
	if t > 0.6 and _scene_cap == 0:
		_scene_cap = 1
		world.hud.cine_line("", "jupiter.   2011.   three days after the landing.")
	if t > 2.2 and _scene_cap == 1:
		_scene_cap = 2
		world.flash(0.35)
		if _jsun:
			_jsun.light_energy = 2.6
			get_tree().create_timer(0.15).connect("timeout", self, "_unbolt")
	if t > 4.8 and _scene_cap == 2:
		_scene_cap = 3
		if _lines.empty():
			world.hud.cine_line("", "")
	if t < 5.0:
		_shot(j + Vector3(-78, 28, -72), j + Vector3(-60, 19, -57), j + Vector3(0, 2, 0), j + Vector3(0, 4, 0), t / 5.0)
	elif t < 8.8:
		var l = _deck(LANDER)
		_shot(l + Vector3(-7, 1.2, -9), l + Vector3(-9.5, 2.3, -4), l + Vector3(0, 2.6, 0), l + Vector3(0, 2.2, 0), (t - 5.0) / 3.8)
	elif t < 13.0:
		var d = Vector3(a.x - c.x, 0, a.z - c.z).normalized()
		var side = d.rotated(Vector3.UP, 0.65)
		_shot(c + side * 4.2 + Vector3(0, 1.45, 0), c + side * 3.3 + Vector3(0, 1.55, 0), c + Vector3(0, 1.35, 0), c + Vector3(0, 1.5, 0), (t - 8.8) / 4.2)
	elif t < ARRIVAL_LEN:
		var d = Vector3(a.x - c.x, 0, a.z - c.z).normalized()
		var right = d.cross(Vector3.UP)
		_shot(c - d * 2.0 + right * 0.9 + Vector3(0, 1.9, 0), c - d * 1.7 + right * 0.8 + Vector3(0, 1.85, 0), a + Vector3(0, 1.0, 0), a + Vector3(0, 1.3, 0), (t - 13.0) / 2.5)
		if is_instance_valid(_beam):
			_beam.visible = true
			var m: SpatialMaterial = _beam.material_override
			m.albedo_color.a = clamp((t - 13.4) / 1.4, 0.0, 1.0) * 0.55
		if t > 14.9 and _scene_cap == 3:
			_scene_cap = 4
			world.flash(1.0)
			Audio.play("teleport", -8.0, 1.3)
	else:
		_scene_end()


## Every machine on the platform: mateo has his case back. His scene.
func _mateo_scene(by: Vector3) -> void:
	var m = crew[4] if crew.size() > 4 else null
	if m == null or not is_instance_valid(m):
		return
	_mateo_at = m.global_transform.origin
	_mateo_at.y = deck_y
	var d = Vector3(by.x - _mateo_at.x, 0, by.z - _mateo_at.z)
	_mateo_dir = d.normalized() if d.length() > 0.3 else Vector3(0, 0, -1)
	m.kneel_to = 1.0
	m.head_down = 0.35
	# the camera goes round him on whichever side has room
	var r = _mateo_dir.cross(Vector3.UP)
	_side = 1.0
	for sd in [1.0, -1.0]:
		var ok = true
		for k in [1.5, 2.5, 3.5, 4.3]:
			var q = _mateo_at + r * sd * k
			if not nav.is_open(q):
				ok = false
		if ok:
			_side = sd
			break
	_out_dir = _clear_dir(_mateo_at, -_mateo_dir)
	# his lines are on the radio for everyone up there (in the scene or not); nothing else now
	_lines = []
	var list = []
	for ln in MATEO_SCENE:
		list.append([ln[0], ln[1], ln[2], ln[3]])
	_radio_at(list)
	# the case on the deck in front of him, hinge away from him
	if is_instance_valid(_case):
		_place_case(-1, _mateo_at + _mateo_dir * 0.78 + Vector3(0, 0.2, 0), true)
		_case.global_transform.basis = Basis(Vector3.UP, atan2(_mateo_dir.x, _mateo_dir.z))
		if _case_it and is_instance_valid(_case_it):
			_case_it.queue_free()
			_case_it = null
	if _where == "jupiter" and here():
		_scene_start("mateo")
		Audio.play("mateo_theme", -5.0)


func _mateo_step() -> void:
	var t = _scene_t
	var m = _mateo_at
	var f = _mateo_dir
	var r = f.cross(Vector3.UP) * _side
	var cc = m + f * 0.78
	var mateo = crew[4]
	var head = m + Vector3(0, 1.2, 0)
	if is_instance_valid(mateo) and not mateo.gone and mateo._j.get("head"):
		head = mateo._j.head.global_transform.origin + Vector3(0, 0.1, 0)
	# the lid comes up
	if is_instance_valid(_case_lid):
		_case_lid.rotation.x = lerp(0.0, 1.9, smoothstep(3.4, 5.2, t))
	if is_instance_valid(mateo) and not mateo.gone:
		mateo.head_down = 0.42 if t < 15.0 else (0.05 if t < 29.5 else lerp(0.05, -0.25, smoothstep(29.5, 31.0, t)))
	if t < 7.5:
		_shot(m + r * 3.6 + f * 1.5 + Vector3(0, 1.3, 0), m + r * 3.0 + f * 1.2 + Vector3(0, 1.2, 0), m + f * 0.45 + Vector3(0, 0.75, 0), m + f * 0.45 + Vector3(0, 0.8, 0), t / 7.5)
	elif t < 15.0:
		# over his shoulder, into the case: his notes, the photo
		_shot(m - r * 0.85 + f * 0.15 + Vector3(0, 1.2, 0), m - r * 0.7 + f * 0.3 + Vector3(0, 1.0, 0), cc + Vector3(0, 0.02, 0), cc + f * 0.03, (t - 7.5) / 7.5)
	elif t < 21.5:
		# low, from the side: him on one knee; past him, the keys, much closer than they were
		_shot(m + r * 4.2 - f * 0.6 + Vector3(0, 0.55, 0), m + r * 3.6 - f * 0.4 + Vector3(0, 0.6, 0), m - r * 6.0 + Vector3(0, 1.1, 0), m - r * 6.0 + Vector3(0, 1.2, 0), (t - 15.0) / 6.5)
	elif t < 29.5:
		# his visor, close: behind him, closer still
		_shot(m + f * 1.7 + r * 0.35 + Vector3(0, 1.15, 0), m + f * 1.3 + r * 0.25 + Vector3(0, 1.17, 0), head - Vector3(0, 0.08, 0), head, (t - 21.5) / 8.0)
	elif t < MATEO_TAKEN:
		# "look at it": from beside him, out over the clouds
		var out = _out_dir
		_shot(m + r * 0.6 + Vector3(0, 1.3, 0), m + r * 0.65 + out * 0.3 + Vector3(0, 1.5, 0), head, m + out * 90.0 + Vector3(0, -14.0, 0), (t - 29.5) / 2.4)
	elif t < 35.0:
		# the dark: the camera waits over the place he was
		var ph = _photo_spot()
		_shot(_after_cam(0.0), _after_cam(0.0), ph - r * 0.2, ph - r * 0.2, 0.0)
	elif t < 40.5:
		# the lights come back: him on the deck, the open case, the photo of the five of them
		var bt = _body_at()
		_shot(bt + r * 3.4 - f * 1.2 + Vector3(0, 1.7, 0), bt + r * 2.7 - f * 0.9 + Vector3(0, 1.3, 0), bt + Vector3(0, 0.1, 0), bt, (t - 35.0) / 5.5)
	elif t < MATEO_END:
		_stand_step(t)
	else:
		_scene_end()


## Every machine: the keys take mateo. Lights out; when they come back he is lying there.
func _mateo_taken() -> void:
	var m = crew[4] if crew.size() > 4 else null
	# only his last line is cut short; caseoh's still come
	for ln in _lines.duplicate():
		if ln[1] == "mateo o algo":
			_lines.erase(ln)
	_leave_things()
	if _where != "jupiter":
		return
	_blackout = 2.8
	Audio.play("radio_static", -2.0, 0.85)
	for k in 6:
		get_tree().create_timer(0.15 + k * 0.22).connect("timeout", Audio, "play", ["key_hop", -3.0, rand_range(0.75, 1.0)])
	if world.hud and here():
		world.hud.cine_line("", "")
		world.hud.fade(1.0, 0.12)
		get_tree().create_timer(2.8).connect("timeout", world.hud, "fade", [0.0, 2.2 if _scene == "mateo" else 1.5])
		if _scene != "mateo":
			get_tree().create_timer(3.0).connect("timeout", world.hud, "subtitle", ["mateo o algo was taken.", 4.0])


## After: his case open on the deck, the photo, his helmet (a team coming back finds it so).
func _mateo_aftermath() -> void:
	_leave_things()
	if is_instance_valid(_case):
		_place_case(-1, _mateo_at + _mateo_dir * 0.78 + Vector3(0, 0.2, 0), true)
		if _case_it and is_instance_valid(_case_it):
			_case_it.queue_free()
			_case_it = null
	if is_instance_valid(_case_lid):
		_case_lid.rotation.x = 1.9


## Where the photo lies after: on the deck beside where he knelt (the camera's side).
## Mateo's body: the operative ragdoll in his white suit, his helmet and stripe on.
func _lay_body(at: Vector3, yaw: float, push: Vector3) -> void:
	if world.headless or (_body and is_instance_valid(_body)):
		return
	_body = Ragdoll.new()
	_body.build(world, Color(0.9, 0.9, 0.9), at, yaw, push)
	CrewAI.whiten(_body, {})
	var head = _body.bodies.get("head")
	if head:
		var nv = head.find_node("nvg", true, false)
		if nv:
			nv.visible = false
		var h = Spatial.new()
		head.add_child(h)
		h.translation = Vector3(0, 0.1, 0)
		CrewAI.helmet_model(h)
	var torso = _body.bodies.get("torso")
	if torso:
		Models.part(torso, Models.box(Vector3(0.44, 0.08, 0.3)), Mats.std(CREW[4][1], 0.6), Vector3(0, 0.42, 0))
	Models.set_layers(_body, 1 | Geo.VIS_ACTOR)


## Where mateo's body came to rest (its chest), or where he knelt.
func _body_at() -> Vector3:
	if _body and is_instance_valid(_body) and _body.bodies.get("torso"):
		var p = _body.bodies["torso"].global_transform.origin
		return Vector3(p.x, deck_y, p.z)
	return _mateo_at


func _photo_spot() -> Vector3:
	var r = _mateo_dir.cross(Vector3.UP) * _side
	return _mateo_at + _mateo_dir * 0.1 + r * 0.45 + Vector3(0, 0.012, 0)


## Where the camera looks at it from.
func _after_cam(k: float) -> Vector3:
	var f = _mateo_dir
	var r = f.cross(Vector3.UP) * _side
	var p = _photo_spot()
	return p + (r * 1.15 - f * 0.55 + Vector3(0, 0.85, 0)).linear_interpolate(r * 0.78 - f * 0.38 + Vector3(0, 0.6, 0), k)


## The direction from p with the longest clear view out (over the edge into the clouds).
func _clear_dir(p: Vector3, prefer: Vector3) -> Vector3:
	var best = prefer
	var best_score = -1e9
	for i in 24:
		var a = i * TAU / 24.0
		var d = Vector3(cos(a), 0, sin(a))
		var clear = 0.0
		for k in range(2, 40):
			var q = p + d * float(k)
			var c: Vector2 = nav.to_cell(q)
			if c.x < 0 or c.y < 0 or c.x >= nav.w or c.y >= nav.h:
				clear = 60.0          # off the deck: nothing but sky and cloud
				break
			if not nav.is_open(q):
				break
			clear = float(k)
		var score = clear + d.dot(prefer) * 3.0
		if score > best_score:
			best_score = score
			best = d
	return best


## What is left of mateo: his body on the deck (in his suit, helmet on), the photo of the five
## of them by his hand.
func _leave_things() -> void:
	var m = crew[4] if crew.size() > 4 else null
	if _mateo_at == Vector3.ZERO and m and is_instance_valid(m):
		_mateo_at = m.global_transform.origin
		_mateo_at.y = deck_y
	var f = _mateo_dir
	var r = f.cross(Vector3.UP) * _side
	var at = _photo_spot()
	var cam = _after_cam(0.5)
	if m and is_instance_valid(m) and not m.gone:
		m.take(Vector3.INF, 0.0, false)
		_lay_body(_mateo_at - f * 0.15, atan2(-f.x, -f.z), -f * 0.8 - r * 0.4 + Vector3(0, 0.4, 0))
	if _photo and is_instance_valid(_photo):
		_photo.get_parent().remove_child(_photo)
		geo.add_child(_photo)
		# flat on the deck, its top away from whoever looks at it from where the camera is
		var d = Vector3(at.x - cam.x, 0, at.z - cam.z).normalized()
		_photo.global_transform = Transform(Basis(Vector3.UP, atan2(-d.x, -d.z) + 0.15) * Basis(Vector3.RIGHT, -PI * 0.5), at)
		_photo.scale = Vector3.ONE * 1.25


# ------------------------------------------------------------------ caseoh's stand, the mechanism
func _solid(n: Node, on: bool) -> void:
	for c in n.get_children():
		if c is CollisionShape:
			c.disabled = not on


func _locker_stand() -> Vector3:
	return _deck(LOCKER) + Vector3(-0.9, 0.05, -1.1)


## Server: caseoh shoots whichever key is closest to one of you (it freezes, and goes flying back).
func _caseoh_shoot(up: Array) -> void:
	var c = crew[0] if crew.size() > 0 else null
	if c == null or not is_instance_valid(c) or c.gone or not c.armed or up.empty():
		return
	var best = -1
	var bd = 1e9
	for i in keys.size():
		var k = keys[i]
		if not is_instance_valid(k) or k.taken or k.dormant > 0.0 or k.stun > 0.3:
			continue
		if _flat(k.global_transform.origin, c.global_transform.origin) > 42.0:
			continue
		var dmin = 1e9
		for t in up:
			dmin = min(dmin, _flat(t.pos, k.global_transform.origin))
		if dmin < 16.0 and dmin < bd:
			bd = dmin
			best = i
	if best < 0:
		return
	var key = keys[best]
	var to = key.global_transform.origin - c.global_transform.origin
	c.rotation.y = atan2(-to.x, -to.z)
	key.stun = 4.5
	var away = Vector3(to.x, 0, to.z).normalized()
	var p = key.global_transform.origin + away * 2.5
	if nav.is_open(p):
		key.global_transform.origin = p
	_emit("shot", [best])


## Server: the mechanism's arms go round: any key near the pad is thrown back and stunned.
func _kblame_pulse() -> void:
	if not is_instance_valid(kblame) or not kblame.visible:
		return
	var c = kblame.global_transform.origin
	var any = false
	for k in keys:
		if not is_instance_valid(k) or k.taken or k.dormant > 0.0:
			continue
		var d = _flat(k.global_transform.origin, c)
		if d < 10.0:
			k.stun = max(k.stun, 3.0)
			var away = Vector3(k.global_transform.origin.x - c.x, 0, k.global_transform.origin.z - c.z).normalized()
			var p = k.global_transform.origin + away * 3.0
			if nav.is_open(p):
				k.global_transform.origin = p
			any = true
	if any:
		_emit("kpulse", [])


## Every machine: the mechanism comes up through the pad.
func _kblame_arrives() -> void:
	if not is_instance_valid(kblame):
		return
	kblame.visible = true
	_solid(kblame, true)
	if world.headless:
		return
	var at = kblame.global_transform.origin
	Audio.play_at("teleport", at + Vector3(0, 1.5, 0), world, 6.0, 0.9, 90.0)
	if _where == "jupiter" and here():
		world.flash(0.6)
	if is_instance_valid(_beam):
		_fx.append([_beam, _clock + 1.2, "beam"])


func _shot_fx(i: int) -> void:
	if world.headless or i < 0 or i >= keys.size() or crew.empty() or not is_instance_valid(crew[0]):
		return
	crew[0].aim = 2.5
	var to = keys[i].global_transform.origin + Vector3(0, 1.2, 0)
	_gun_fx(crew[0].muzzle(), to)


## A shot: the flash at the muzzle, the tracer, sparks off the key, the crack across the deck.
func _gun_fx(from: Vector3, to: Vector3) -> void:
	if world.headless:
		return
	Audio.play_at("rifle_shot", from, world, 4.0, rand_range(0.95, 1.05), 160.0)
	var d = to - from
	if d.length() < 0.2:
		return
	var tm = SpatialMaterial.new()
	tm.flags_unshaded = true
	tm.flags_transparent = true
	tm.params_blend_mode = SpatialMaterial.BLEND_MODE_ADD
	tm.albedo_color = Color(1.0, 0.85, 0.4, 0.9)
	var tr = Models.part(world, Models.cyl(0.025, 0.025, d.length(), 6, 1), tm, from + d * 0.5)
	tr.global_transform.basis = Models.basis_y(d.normalized())
	tr.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	_fx.append([tr, _clock + 0.07, ""])
	var fl = Geo.omni(world, from, Color(1.0, 0.8, 0.45), 3.0, 6.0)
	_fx.append([fl, _clock + 0.06, ""])
	var sp = CPUParticles.new()
	sp.one_shot = true
	sp.emitting = true
	sp.amount = 18
	sp.lifetime = 0.45
	sp.explosiveness = 1.0
	sp.spread = 180.0
	sp.initial_velocity = 5.0
	sp.gravity = Vector3(0, -12, 0)
	sp.scale_amount = 0.05
	var pm = SpatialMaterial.new()
	pm.flags_unshaded = true
	pm.albedo_color = Color(1.0, 0.7, 0.3)
	var qm = QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	qm.material = pm
	pm.params_billboard_mode = SpatialMaterial.BILLBOARD_ENABLED
	sp.mesh = qm
	world.add_child(sp)
	sp.global_transform.origin = to
	_fx.append([sp, _clock + 1.0, ""])


func _pulse_fx() -> void:
	if world.headless or not is_instance_valid(kblame):
		return
	var c = kblame.global_transform.origin
	_ring_fx(c, 20.0, 0.6, Color(0.7, 0.9, 1.0))
	Audio.play_at("khaby_servo", c + Vector3(0, 1.9, 0), world, 2.0, 0.8, 50.0)
	var tw = create_tween()
	tw.tween_property(kblame, "presenting", 1.0, 0.2)
	tw.tween_interval(0.6)
	tw.tween_property(kblame, "presenting", 0.0, 0.5)


## A flat ring of light that grows out from a point and fades.
func _ring_fx(at: Vector3, size: float, dur: float, col: Color) -> void:
	var m = SpatialMaterial.new()
	m.flags_unshaded = true
	m.flags_transparent = true
	m.params_blend_mode = SpatialMaterial.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, 0.8)
	var r = Models.part(world, Models.torus(0.92, 1.0, 48, 4), m, at + Vector3(0, 0.08, 0))
	r.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	r.scale = Vector3.ONE * 0.5
	var tw = create_tween().set_parallel(true)
	tw.tween_property(r, "scale", Vector3(size * 0.5, 1.0, size * 0.5), dur)
	tw.tween_property(m, "albedo_color:a", 0.0, dur)
	_fx.append([r, _clock + dur + 0.1, ""])


func _fx_update() -> void:
	for f in _fx.duplicate():
		if f[2] == "beam":
			if is_instance_valid(f[0]):
				f[0].visible = _clock < f[1]
				var m: SpatialMaterial = f[0].material_override
				m.albedo_color.a = clamp((f[1] - _clock) / 1.2, 0.0, 1.0) * 0.6
			if _clock >= f[1]:
				_fx.erase(f)
			continue
		if _clock >= f[1]:
			if is_instance_valid(f[0]):
				f[0].queue_free()
			_fx.erase(f)


# ------------------------------------------------------------------ the keyscient: the server
func _boss_brain(delta: float, up: Array) -> void:
	if _b_state != "up":
		return
	_b_t += delta
	var ph = int(clamp(_b_phase - 1, 0, 2))
	var bc = _clock < _bcast_until
	if _b_open:
		if _b_t > BOSS_OPEN[ph] and not bc:
			_b_t = 0.0
			_emit("eyes", [0, -1])
	elif _b_t > BOSS_SHUT[ph]:
		_b_t = 0.0
		var tgt = -1
		if not up.empty():
			tgt = up[rng.randi() % up.size()].id
		_emit("eyes", [1, tgt])
	_b_next -= delta
	if _b_next > 0.0 or not _b_open or up.empty():
		return
	var opts = [["teeth", 3.0]]
	if ph >= 1:
		opts.append(["turn", 1.5])
	if ph >= 2 and _clock > _bcast_until + 10.0:
		opts.append(["bcast", 1.6])
	var tot = 0.0
	for o in opts:
		tot += o[1]
	var r = rng.randf() * tot
	var pick = "teeth"
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			pick = o[0]
			break
	var busy = 3.0
	match pick:
		"teeth":
			var tel = [1.7, 1.4, 1.15][ph]
			var args = [tel]
			for n in 1 + ph:
				var t = up[rng.randi() % up.size()]
				var at = t.pos + (Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5)) if n > 0 else Vector3.ZERO)
				args.append(at.x)
				args.append(at.z)
			_emit("teeth", args)
			busy = tel + 1.4
		"turn":
			_emit("turn", [2.4])
			busy = 3.6
		"bcast":
			if not _b_open:
				_emit("eyes", [1, -1])
			_emit("bcast", [5.0])
			busy = 6.0
	_b_next = busy + rng.randf_range(BOSS_ATTACK[ph] * 0.45, BOSS_ATTACK[ph])


## Server: a photo of its face. With its eyes shut it tears; open, it barely notices.
func _boss_photo(pid: int, score: float) -> void:
	if _b_hp <= 0.0 or _b_state != "up":
		return
	var shut = not _b_open
	var dmg = max(0.0, score - 25.0) * (0.6 if shut else 0.1)
	if dmg <= 0.0:
		return
	_b_hp = max(0.0, _b_hp - dmg)
	world.award(pid, int(dmg * 3.0), "photo")
	_emit("bhp", [_b_hp, _b_hp_max, pid, dmg, 1 if shut else 0])
	var frac = _b_hp / max(_b_hp_max, 1.0)
	if _b_phase == 1 and frac < 0.66:
		_emit("bphase", [2])
	elif _b_phase == 2 and frac < 0.33:
		_emit("bphase", [3])
	if _b_hp <= 0.0:
		mission_set("keyscient", 1, pid)


# ------------------------------------------------------------------ the keyscient: every machine
func _boss_target_pos() -> Vector3:
	var a: Vector3 = BOSS_AT[int(clamp(_b_phase - 1, 0, 2))]
	return _deck(Vector2(a.x, a.z), a.y)


func _boss_face_pos() -> Vector3:
	if _boss and is_instance_valid(_boss):
		return _boss.global_transform.origin
	return _boss_target_pos()


func _boss_place(delta: float) -> void:
	var target = _boss_target_pos()
	_b_pos = target if delta <= 0.0 else _b_pos.linear_interpolate(target, clamp(delta * 0.35, 0.0, 1.0))
	var y = _b_pos.y
	match _b_state:
		"under":
			y = deck_y - 110.0
		"rising":
			y = lerp(deck_y - 62.0, _b_pos.y, smoothstep(4.2, 11.0, _clock - _b_since))
		"dying":
			y = lerp(_b_pos.y, deck_y - 130.0, smoothstep(2.0, 8.5, _clock - _b_since))
	var turn = 0.0
	if _clock - _b_turn < 2.4:
		turn = sin(clamp((_clock - _b_turn) / 2.4, 0.0, 1.0) * PI) * 1.45
	var sway = sin(_clock * 0.35) * 0.05 + (sin(_clock * 23.0) * 0.01 if _b_state == "dying" else 0.0)
	_boss.global_transform = Transform((Basis(Vector3.UP, PI * 0.5 + turn) * Basis(Vector3.BACK, sway)).scaled(Vector3.ONE * BOSS_SCALE), Vector3(_b_pos.x, y, _b_pos.z))
	_boss.visible = _b_state != "under"


var _b_shut = 1.0
var _b_shut_n = 0
var _glitch_t = 0.0
var _amb_boss = false


func _boss_update(delta: float) -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	_boss_place(delta)
	var shut_target = 0.0 if _b_open else 1.0
	if _b_state == "under" or (_b_state == "rising" and _clock - _b_since < 11.6):
		shut_target = 1.0
	elif _b_state == "rising":
		shut_target = 0.0
	_b_shut = move_toward(_b_shut, shut_target, delta * 6.0)
	var look = player().cam.global_transform.origin if player() else _deck(Vector2.ZERO, 1.6)
	var me = Net.my_id() if Net.active() else 1
	if _b_target >= 0 and _b_target != me and world.avatars.has(_b_target):
		look = world.avatars[_b_target].global_transform.origin + Vector3(0, 1.6, 0)
	_glitch_t = max(0.0, _glitch_t - delta)
	var bc = _clock < _bcast_until
	var glitch = 0.12 + _match / 100.0 * 0.6 + (0.5 if bc else 0.0) + _glitch_t * 2.0
	var tear = smoothstep(0.5, 2.5, _clock - _b_since) if _b_state == "dying" else 0.0
	KeyscientModel.animate(_boss, look, _b_shut, glitch, tear)
	# its hum, while it is up and you are up there with it
	var want = (_b_state == "up" or _b_state == "rising") and _where == "jupiter" and here()
	if want != _amb_boss:
		_amb_boss = want
		Audio.ambient("amb_keyscient" if want else "", -5.0, 1)


## This machine: does it know your face yet? It learns while its eyes are on you and yours on it.
func _match_update(delta: float) -> void:
	var live = stage == 6 and _b_state == "up" and _where == "jupiter" and here() and not world.dying and not world.my_out and _scene == ""
	if not live:
		_match = max(0.0, _match - 30.0 * delta)
		_watched_me = false
		return
	var me = Net.my_id() if Net.active() else 1
	var bc = _clock < _bcast_until
	var on_me = _b_open and (_b_target == me or _b_target < 0 or bc)
	if on_me and not _watched_me and _b_target == me:
		Audio.play("keyscient_see", -5.0)
		world.hud.subtitle("it is looking at you.   look away.", 2.2)
	_watched_me = on_me
	var cam: Camera = player().cam
	var to = _boss_face_pos() - cam.global_transform.origin
	var looking = to.length() < 120.0 and (-cam.global_transform.basis.z).dot(to.normalized()) > cos(deg2rad(24.0))
	if on_me and looking:
		_match += MATCH_RATE[int(clamp(_b_phase - 1, 0, 2))] * (2.2 if bc else 1.0) * delta
	else:
		_match = max(0.0, _match - 24.0 * delta)
	if _match >= 100.0:
		_match = 0.0
		_die_boss("it learned your face.\nit will know you anywhere now. even back on earth.")
	# a brain heals a little when nothing has hit it for a while
	_regen_wait -= delta
	if _regen_wait <= 0.0 and Game.brain_cells < 100.0:
		Game.brain_cells = min(100.0, Game.brain_cells + 4.0 * delta)


func _hurt(amount: float, why: String, push := Vector3.ZERO) -> void:
	var pl = player()
	if pl == null or world.my_out or world.dying or world.completing or not here() or _where != "jupiter":
		return
	Game.brain_cells = max(0.0, Game.brain_cells - amount)
	_regen_wait = 5.0
	pl.add_trauma(clamp(amount / 50.0, 0.3, 1.0))
	world.flash(clamp(amount / 70.0, 0.2, 0.8))
	Audio.play("land_thud", -2.0, 0.7)
	if push != Vector3.ZERO:
		pl.knock(push)
	if Game.brain_cells <= 0.0:
		_die_boss(why)


func _die_boss(msg: String) -> void:
	world.kill("keyscient", msg)
	if Net.active():
		Net.request("died", [msg])


# ---- its attacks (every machine draws them; each machine hurts only its own operative)
func _teeth_start(at: Vector3, tel: float) -> void:
	if world.headless:
		return
	_warn_ring(at, tel)
	var tooth = Spatial.new()
	world.add_child(tooth)
	var iron = Mats.std(Color(0.09, 0.07, 0.06), 0.9, 0.3)
	Models.part(tooth, Models.box(Vector3(1.3, 3.4, 0.9)), iron, Vector3(0, 1.7, 0))
	Models.part(tooth, Models.box(Vector3(0.7, 1.2, 0.9)), iron, Vector3(0.4, -0.3, 0), Vector3(0, 0, 20))
	tooth.global_transform.origin = at + Vector3(0, 60.0, 0)
	_teeth.append({"node": tooth, "at": at, "t": 0.0, "tel": tel, "hit": false})


func _teeth_update(delta: float) -> void:
	for d in _teeth.duplicate():
		d.t += delta
		var n: Spatial = d.node
		if not is_instance_valid(n):
			_teeth.erase(d)
			continue
		var fall = 0.5
		if d.t > d.tel - fall:
			var u = clamp((d.t - (d.tel - fall)) / fall, 0.0, 1.0)
			n.global_transform.origin = d.at + Vector3(0, lerp(60.0, 0.0, u * u), 0)
		if d.t >= d.tel and not d.hit:
			d.hit = true
			Audio.play_at("teeth_fall", d.at + Vector3(0, 1, 0), world, 4.0, rand_range(0.9, 1.05), 90.0)
			_ring_fx(d.at, 9.0, 0.45, Color(1.0, 0.6, 0.4))
			_teeth_hit(d.at)
		if d.t > d.tel + 1.6:
			n.global_transform.origin = d.at + Vector3(0, -(d.t - d.tel - 1.6) * 3.0, 0)
		if d.t > d.tel + 2.6:
			n.queue_free()
			_teeth.erase(d)


func _teeth_hit(at: Vector3) -> void:
	if player() == null or not here() or world.my_out or world.dying or _where != "jupiter":
		return
	var p = player().global_transform.origin
	var dist = _flat(p, at)
	var away = Vector3(p.x - at.x, 0, p.z - at.z)
	away = away.normalized() if away.length() > 0.05 else Vector3(1, 0, 0)
	if dist < 3.5 and p.y - deck_y < 3.0:
		_hurt(60.0, "its tooth came down on you.\nyou were standing in its shadow.", away * 9.0 + Vector3(0, 5.0, 0))
	elif dist < 8.0:
		player().add_trauma(0.45)


func _warn_ring(at: Vector3, wlen: float) -> void:
	if world.headless:
		return
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float prog = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring = smoothstep(0.86, 0.93, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float fill = (1.0 - step(prog, r)) * (1.0 - step(1.0, r)) * 0.3;
	float pulse = 0.65 + 0.35 * sin(TIME * (10.0 + 30.0 * prog));
	ALBEDO = vec3(1.0, 0.08, 0.04) * (ring * 0.9 + fill) * pulse;
}
"""
	var m = ShaderMaterial.new()
	m.shader = _ring_shader
	var mi = MeshInstance.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(7.0, 7.0)
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	mi.global_transform.origin = at + Vector3(0, 0.05, 0)
	_warns.append({"node": mi, "t": 0.0, "dur": wlen})


func _warns_update(delta: float) -> void:
	for w in _warns.duplicate():
		w.t += delta
		if not is_instance_valid(w.node) or w.t > w.dur:
			if is_instance_valid(w.node):
				w.node.queue_free()
			_warns.erase(w)
			continue
		w.node.material_override.set_shader_param("prog", w.t / w.dur)


func _turn_start(dur: float) -> void:
	_b_turn = _clock
	if world.headless or _where != "jupiter" or not here():
		return
	Audio.play_at("keyscient_turn", _boss_face_pos(), world, 10.0, 1.0, 400.0)
	world.hud.subtitle("it is turning.   get down!   (crouch)", 2.2)
	get_tree().create_timer(2.15).connect("timeout", self, "_turn_hit")


func _turn_hit() -> void:
	if player() == null or not here() or world.my_out or world.dying or _where != "jupiter":
		return
	player().add_trauma(0.9)
	world.flash(0.25)
	if not player().crouching and player().is_on_floor():
		# the whole deck lurches: thrown toward the far side
		_hurt(16.0, "the deck threw you off.\nhold on when it turns.", Vector3(-7.0, 4.5, rand_range(-2.0, 2.0)))


func _bcast_start(dur: float) -> void:
	_bcast_until = _clock + dur
	if world.headless or _where != "jupiter" or not here():
		return
	Audio.play("eas_alert", -4.0)
	_ensure_ui()
	_ui_card.visible = true
	get_tree().create_timer(0.6).connect("timeout", self, "_card_off")


func _card_off() -> void:
	if _ui_card and _scene != "intro":
		_ui_card.visible = false


func _boss_hit_fx(pid: int, dmg: float, shut: bool) -> void:
	if pid < 0 or world.headless or _where != "jupiter" or not here():
		return
	_glitch_t = 0.5
	Audio.play_at("static_burst", _boss_face_pos(), world, 6.0, rand_range(0.8, 1.1), 400.0)
	var me = Net.my_id() if Net.active() else 1
	if pid == me:
		world.hud.subtitle("the picture tore into it." if shut else "its eyes were open: barely a scratch.", 2.2)


# ---- the tape over everything (this machine)
func _ensure_ui() -> void:
	if _ui and is_instance_valid(_ui):
		return
	_ui = CanvasLayer.new()
	_ui.layer = 57
	# beside the hud, at full resolution (the world sits in the low-res 3d viewport on potato:
	# a layer in there came out twice the size and in the wrong place, over the hud)
	var host = world.hud.get_parent() if world.hud and world.hud.get_parent() else world
	host.add_child(_ui)
	_ui_flash = TextureRect.new()
	_ui_flash.texture = load("res://textures/keyscient_face.png")
	_ui_flash.expand = true
	_ui_flash.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UI.full_rect(_ui_flash)
	_ui_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_flash.visible = false
	_ui.add_child(_ui_flash)
	_ui_card = TextureRect.new()
	_ui_card.texture = load("res://textures/eas_card.png")
	_ui_card.expand = true
	_ui_card.stretch_mode = TextureRect.STRETCH_SCALE
	UI.full_rect(_ui_card)
	_ui_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_card.visible = false
	_ui.add_child(_ui_card)
	_ui_ts = UI.label("", 17, Color(1, 1, 1, 0.85), "medium")
	_ui_ts.anchor_top = 1.0
	_ui_ts.anchor_bottom = 1.0
	_ui_ts.margin_left = 30
	_ui_ts.margin_top = -178
	_ui.add_child(_ui_ts)
	_ui_match = UI.label("", 18, Color(1, 1, 1, 0.9), "medium", Label.ALIGN_CENTER)
	_ui_match.anchor_left = 0.5
	_ui_match.anchor_right = 0.5
	_ui_match.margin_left = -320
	_ui_match.margin_right = 320
	_ui_match.margin_top = 150
	_ui.add_child(_ui_match)
	_ui_bar = ColorRect.new()
	_ui_bar.anchor_left = 0.5
	_ui_bar.anchor_right = 0.5
	_ui_bar.margin_top = 178
	_ui_bar.margin_bottom = 182
	_ui_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_ui_bar)
	_ui_warn = UI.label("", 44, Color(1, 1, 1), "medium", Label.ALIGN_CENTER)
	_ui_warn.anchor_left = 0.0
	_ui_warn.anchor_right = 1.0
	_ui_warn.anchor_top = 0.42
	_ui_warn.anchor_bottom = 0.42
	_ui.add_child(_ui_warn)


func _ui_update(delta: float) -> void:
	var tape = here() and _where == "jupiter" and (_scene == "intro" or (stage == 6 and _b_state == "up") or _scene == "finale") and not world.dying
	var vhs = 0.0
	if tape:
		_ensure_ui()
		var bc = _clock < _bcast_until
		vhs = 0.22 + 0.6 * _match / 100.0 + (0.35 if bc else 0.0) + _glitch_t
		if _scene == "intro":
			vhs = 0.85 if _scene_t < 4.2 else 0.45
		elif _scene == "finale":
			vhs = max(0.0, 0.6 - _scene_t * 0.07)
		var secs = int(_clock) % 60
		_ui_ts.visible = true
		_ui_ts.text = "%s PLAY   JUL 13 2011   03:%02d:%02d   CH 0" % [">" if int(_clock * 2.0) % 2 == 0 else "  ", int(_clock / 60.0) % 60, secs]
		var show_match = stage == 6 and _scene == ""
		_ui_match.visible = show_match
		_ui_bar.visible = show_match
		if show_match:
			var m = int(_match)
			if bc:
				_ui_match.text = "it is looking at everyone   ·   face match %d%%" % m
			elif _watched_me:
				_ui_match.text = "it is looking at you   ·   face match %d%%" % m
			elif not _b_open:
				_ui_match.text = "its eyes are shut   ·   photograph it"
			else:
				_ui_match.text = "it is looking at someone else   ·   face match %d%%" % m
			var k = _match / 100.0
			_ui_match.add_color_override("font_color", Color(1.0, 1.0 - k * 0.8, 1.0 - k * 0.85) if _b_open else Color(0.7, 1.0, 0.75))
			_ui_bar.margin_left = -180
			_ui_bar.margin_right = -180 + 360.0 * k
			_ui_bar.color = Color(1.0, 0.2, 0.12, 0.85)
		if bc and _scene == "":
			_ui_warn.text = "DO NOT LOOK AT IT" if int(_clock * 3.0) % 2 == 0 else ""
		elif _scene != "intro":
			_ui_warn.text = ""
		# now and then, for a frame, it is right there
		if stage == 6 and _b_phase >= 2 and _scene == "":
			_flash_t -= delta
			if _flash_t <= 0.0:
				_flash_t = rand_range(14.0, 26.0)
				_ui_flash.visible = true
				Audio.play("static_burst", -10.0, 1.3)
				get_tree().create_timer(0.07).connect("timeout", self, "_flash_off")
	elif _ui and is_instance_valid(_ui):
		_ui_ts.visible = false
		_ui_match.visible = false
		_ui_bar.visible = false
		_ui_warn.text = ""
		_ui_card.visible = false
	if world.post and here():
		world.post.set_shader_param("vhs", vhs if not world.dying else world.post.get_shader_param("vhs"))
	# its bar
	var bar = here() and _where == "jupiter" and stage == 6 and _b_state == "up" and _scene == "" and not world.dying
	if bar:
		world.hud.boss(true, "the jupiter keyscient", _b_hp / max(_b_hp_max, 1.0), "eyes shut: photograph it" if not _b_open else "eyes open: look away", not _b_open)
		_boss_shown = true
	elif _boss_shown:
		_boss_shown = false
		world.hud.boss(false)


func _flash_off() -> void:
	if _ui_flash:
		_ui_flash.visible = false


# ------------------------------------------------------------------ the scenes after mateo
## The stand-in caseoh for mateo's scene: where he starts running from, where he kneels.
func _ensure_actor() -> void:
	if _actor and is_instance_valid(_actor):
		return
	_actor = CrewAI.actor(CREW[0][0], CREW[0][1])
	world.add_child(_actor)
	var m = _mateo_at
	var f = _mateo_dir
	var r = f.cross(Vector3.UP) * _side
	var bt = _body_at()
	var cc = m + f * 0.78
	_actor_k = bt + r * 0.9
	for q in [bt - f * 0.9, bt + r * 0.9, bt - r * 0.9, bt + f * 0.9]:
		if nav.is_open(q) and _flat(q, cc) > 1.1 and _flat(q, _photo_spot()) > 0.5:
			_actor_k = q
			break
	_actor_k.y = deck_y
	var c0 = crew[0].global_transform.origin if is_instance_valid(crew[0]) else _deck(CREW[0][2])
	var d = Vector3(c0.x - _actor_k.x, 0, c0.z - _actor_k.z)
	if d.length() > 12.0 or d.length() < 3.0:
		d = (d.normalized() if d.length() > 0.1 else -f) * 11.0
	_actor_start = _actor_k + d
	_actor.global_transform.origin = _actor_start


## Move the stand-in: where, facing which way, how fast its legs go.
func _actor_at(pos: Vector3, face: Vector3, spd: float) -> void:
	_actor.global_transform.origin = Vector3(pos.x, deck_y, pos.z)
	var d = Vector3(face.x, 0, face.z)
	if d.length() > 0.01:
		_actor.rotation.y = atan2(-d.x, -d.z)
	_actor._animate(_dt, spd)


func _once(key: String) -> bool:
	if _said.has(key):
		return false
	_said[key] = true
	return true


## Caseoh finds him; caseoh at the lander's kit; caseoh shooting; the mechanism comes up.
func _stand_step(t: float) -> void:
	var m = _mateo_at
	if crew.size() > 0 and is_instance_valid(crew[0]):
		crew[0].visible = false             # (the stand-in plays him now)
	_ensure_actor()
	var k = _actor_k
	var lk = _deck(LOCKER)
	var ls = _locker_stand()
	var run = (k - _actor_start)
	run.y = 0.0
	if t < 45.5:
		# he comes running, and goes down on his knees by mateo
		var u = clamp((t - 40.5) / 2.8, 0.0, 1.0)
		var pos = _actor_start.linear_interpolate(k, u)
		if u < 1.0:
			_actor_at(pos, run, 4.6)
		else:
			_actor.kneel_to = 1.0
			_actor.head_down = 0.5
			_actor_at(k, m - k, 0.0)
		var side = run.normalized().cross(Vector3.UP)
		_shot(k + side * 5.5 - run.normalized() * 2.0 + Vector3(0, 1.6, 0), k + side * 4.4 + Vector3(0, 1.3, 0), pos + Vector3(0, 1.2, 0), k + Vector3(0, 0.8, 0), (t - 40.5) / 5.0)
	elif t < 50.0:
		# his visor, close, bowed over him
		var bt = _body_at()
		_actor_at(k, bt - k, 0.0)
		var fd = Vector3(bt.x - k.x, 0, bt.z - k.z).normalized()
		var head = _actor._j.head.global_transform.origin if _actor._j.get("head") else k + Vector3(0, 1.2, 0)
		_shot(k + fd * 2.3 + fd.cross(Vector3.UP) * 0.9 + Vector3(0, 1.05, 0), k + fd * 1.9 + fd.cross(Vector3.UP) * 0.7 + Vector3(0, 1.0, 0), head - Vector3(0, 0.2, 0), head - Vector3(0, 0.12, 0), (t - 45.5) / 4.5)
	elif t < 52.0:
		# he gets up; he runs for the lander
		_actor.kneel_to = 0.0
		var to_l = Vector3(ls.x - k.x, 0, ls.z - k.z).normalized()
		var go = clamp((t - 50.9) * 4.8, 0.0, 6.0)
		_actor_at(k + to_l * go, to_l, 4.8 if go > 0.0 else 0.0)
		_shot(k - to_l * 3.2 + to_l.cross(Vector3.UP) * 1.2 + Vector3(0, 1.7, 0), k - to_l * 2.6 + to_l.cross(Vector3.UP) * 1.0 + Vector3(0, 1.6, 0), _actor.global_transform.origin + Vector3(0, 1.3, 0), _actor.global_transform.origin + to_l * 4.0 + Vector3(0, 1.3, 0), (t - 50.0) / 2.0)
	elif t < 57.0:
		# the emergency kit: the door, the rifle
		var from = ls + Vector3(ls.x - k.x, 0, ls.z - k.z).normalized() * -3.5
		var u = clamp((t - 52.0) / 1.1, 0.0, 1.0)
		var to_lk = lk - ls
		if u < 1.0:
			_actor_at(from.linear_interpolate(ls, u), ls - from, 4.0)
		elif t < 56.0:
			_actor_at(ls, to_lk, 0.0)
		else:
			_actor_at(ls, _deck(Vector2.ZERO) - ls, 0.0)
		if t > 53.6 and is_instance_valid(_locker_door):
			_locker_door.rotation.y = lerp(_locker_door.rotation.y, -1.9, clamp(_dt * 6.0, 0.0, 1.0))
		if t > 55.0 and not _actor.armed:
			_actor.set_armed(true)
			Audio.play_at("pickup", ls + Vector3(0, 1.2, 0), world, 0.0, 0.7, 30.0)
		var out = Vector3(_deck(Vector2.ZERO).x - ls.x, 0, _deck(Vector2.ZERO).z - ls.z).normalized()
		_shot(ls + out * 3.4 + out.cross(Vector3.UP) * 1.4 + Vector3(0, 1.5, 0), ls + out * 2.8 + out.cross(Vector3.UP) * 1.1 + Vector3(0, 1.45, 0), ls + Vector3(0, 1.2, 0), ls + Vector3(0, 1.3, 0), (t - 52.0) / 5.0)
	elif t < STAND_KBLAME:
		# he turns on them
		_actor.aim = 99.0
		var tgt = _deck(Vector2.ZERO, 1.2)
		var best = 1e9
		for kk in keys:
			if is_instance_valid(kk):
				var d = kk.global_transform.origin.distance_to(ls)
				if d < best:
					best = d
					tgt = kk.global_transform.origin + Vector3(0, 1.2, 0)
		var aim = Vector3(tgt.x - ls.x, 0, tgt.z - ls.z).normalized()
		_actor_at(ls, aim, 0.0)
		for st in [57.7, 58.5, 59.4, 60.4]:
			if t > st and _once("shot%.1f" % st):
				var kk = keys[int(st * 10.0) % keys.size()]
				var to = (kk.global_transform.origin + Vector3(0, 1.2, 0)) if is_instance_valid(kk) else tgt
				_gun_fx(_actor.muzzle(), to)
				if player():
					player().add_trauma(0.12)
		var sd = aim.cross(Vector3.UP)
		_shot(ls - aim * 1.9 + sd * 0.65 + Vector3(0, 1.85, 0), ls - aim * 1.6 + sd * 0.55 + Vector3(0, 1.8, 0), ls + aim * 20.0 + Vector3(0, 1.0, 0), ls + aim * 20.0 + Vector3(0, 1.2, 0), (t - 57.0) / 4.5)
	else:
		# the mechanism, up through its plate
		_actor.aim = 0.0
		_actor_at(ls, _deck(Vector2.ZERO) - ls, 0.0)
		var kb = _deck(KB_AT)
		var mid = (_deck(Vector2.ZERO) - kb)
		mid.y = 0.0
		mid = mid.normalized()
		_shot(kb + mid * 7.0 + mid.cross(Vector3.UP) * 2.0 + Vector3(0, 2.2, 0), kb + mid * 5.8 + mid.cross(Vector3.UP) * 1.6 + Vector3(0, 2.0, 0), kb + Vector3(0, 1.6, 0), kb + Vector3(0, 1.8, 0), (t - STAND_KBLAME) / 5.0)
		if t > 62.4 and _once("kb0") and is_instance_valid(kblame):
			Audio.play_at(KL4X.X[0][1], kblame.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 60.0)
			kblame.talk = KL4X.X[0][2]


## Every machine on the platform: at the pad. The mechanism; caseoh, staying; the door won't open.
func _goodbye_scene() -> void:
	_radio_at(GOODBYE)
	if _where != "jupiter" or not here() or world.dying or world.my_out:
		return
	var kb = _deck(KB_AT)
	var mid = (_deck(Vector2.ZERO) - kb)
	mid.y = 0.0
	player().global_transform.origin = kb + mid.normalized() * 2.8 + Vector3(rand_range(-0.8, 0.8), 0.4, rand_range(-0.8, 0.8))
	player().velocity = Vector3.ZERO
	_scene_start("goodbye")


func _goodbye_step() -> void:
	var t = _scene_t
	var kb = _deck(KB_AT)
	var mid = (_deck(Vector2.ZERO) - kb)
	mid.y = 0.0
	mid = mid.normalized()
	var sd = mid.cross(Vector3.UP)
	if is_instance_valid(_beam):
		_beam.visible = t < 13.4
		var m: SpatialMaterial = _beam.material_override
		var a = smoothstep(0.5, 4.0, t) * 0.5
		if t > 12.6:
			a *= 0.5 + 0.5 * sin(t * 70.0)
		m.albedo_color.a = a
	if t > 0.6 and _once("x1") and is_instance_valid(kblame):
		Audio.play_at(KL4X.X[1][1], kblame.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 60.0)
		kblame.talk = KL4X.X[1][2]
	if t < 5.0:
		_shot(kb + mid * 5.6 + sd * 2.2 + Vector3(0, 2.1, 0), kb + mid * 4.6 + sd * 1.6 + Vector3(0, 1.9, 0), kb + Vector3(0, 1.5, 0), kb + Vector3(0, 1.7, 0), t / 5.0)
	elif t < 11.5:
		# caseoh at the lander: the rifle down, a hand up
		var c = crew[0] if is_instance_valid(crew[0]) else null
		var cp = c.global_transform.origin if c else _locker_stand()
		var cf = -c.global_transform.basis.z if c else -mid
		cf.y = 0.0
		cf = cf.normalized()
		if c:
			c.wave = smoothstep(6.0, 6.8, t)
		_shot(cp + cf * 3.3 + cf.cross(Vector3.UP) * 0.6 + Vector3(0, 1.5, 0), cp + cf * 2.6 + cf.cross(Vector3.UP) * 0.4 + Vector3(0, 1.55, 0), cp + Vector3(0, 1.45, 0), cp + Vector3(0, 1.6, 0), (t - 5.0) / 6.5)
	elif t < GOODBYE_LEN:
		if is_instance_valid(crew[0]):
			crew[0].wave = 0.0
		_shot(kb + mid * 6.5 - sd * 1.5 + Vector3(0, 1.4, 0), kb + mid * 6.0 - sd * 1.2 + Vector3(0, 1.6, 0), kb + Vector3(0, 2.2, 0), kb + Vector3(0, 2.6, 0), (t - 11.5) / 3.0)
		if t > 12.8 and _once("fail"):
			Audio.play("static_burst", 0.0, 0.9)
			world.flash(0.4)
			_glitch_t = 0.6
			if is_instance_valid(kblame):
				Audio.play_at(KL4X.X[2][1], kblame.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 60.0)
				kblame.talk = KL4X.X[2][2]
				kblame.fear = 0.6
	else:
		_scene_end()


## Every machine: the door will not open. Something comes up out of the clouds.
func _intro_scene() -> void:
	_b_state = "rising"
	_b_since = _clock
	if _where != "jupiter" or not here() or world.dying or world.my_out:
		return
	if _scene != "":
		_scene_end()
	if _scene_start("intro"):
		Audio.play("eas_alert", -2.0)
		_ensure_ui()
		_ui_card.visible = true


func _intro_step() -> void:
	var t = _scene_t
	var kb = _deck(KB_AT)
	var face = _boss_face_pos()
	var ffwd = -_boss.global_transform.basis.z if _boss else Vector3(-1, 0, 0)
	if t < 4.2:
		_shot(kb + Vector3(0, 2.0, 0), kb + Vector3(0, 2.0, 0), face, face, 0.0)
	elif t < 11.0:
		if _once("card"):
			_ui_card.visible = false
			Audio.play_at("keyscient_rise", Vector3(face.x, deck_y, face.z), world, 12.0, 1.0, 500.0)
		# from the rail: the clouds break, the bow comes up through them, the shaft after it
		var from = _deck(Vector2(26.0, -3.0), 2.0)
		var look = Vector3(face.x, max(face.y, deck_y - 42.0), face.z)
		_shot(from, from + Vector3(-2.0, 1.2, 0), look, look, 0.0)
		if player():
			player().add_trauma(0.15)
	elif t < INTRO_LEN:
		if _once("eyes"):
			Audio.play("keyscient_see", -2.0)
			Audio.play("static_burst", -4.0)
			_glitch_t = 0.8
		if t > 12.0:
			_ui_warn.text = "THE JUPITER KEYSCIENT"
		_shot(face + ffwd * 26.0 + Vector3(0, -3.5, 0), face + ffwd * 19.0 + Vector3(0, -2.0, 0), face, face, (t - 11.0) / 4.0)
	else:
		_ui_warn.text = ""
		_scene_end()


## Every machine: it comes apart, it goes back down. The mechanism opens the door.
func _finale_scene() -> void:
	_b_state = "dying"
	_b_since = _clock
	_radio_at(FINALE)
	if _boss and not world.headless:
		get_tree().create_timer(0.5).connect("timeout", Audio, "play_at", ["keyscient_scream", _boss_face_pos(), world, 14.0, 1.0, 600.0])
	if _where != "jupiter" or not here() or world.dying or world.my_out:
		return
	_scene_start("finale")


func _finale_step() -> void:
	var t = _scene_t
	var kb = _deck(KB_AT)
	var mid = (_deck(Vector2.ZERO) - kb)
	mid.y = 0.0
	mid = mid.normalized()
	if t < 5.5:
		var edge = _deck(Vector2(24.0, -5.0), 2.2)
		_shot(edge, edge + Vector3(-1.5, 0.8, 0), _boss_face_pos(), _boss_face_pos() + Vector3(0, -4.0, 0), t / 5.5)
		if player():
			player().add_trauma(0.12)
	elif t < 7.6:
		if is_instance_valid(_beam):
			_beam.visible = true
			_beam.material_override.albedo_color.a = smoothstep(5.5, 7.0, t) * 0.55
		if _once("x4") and is_instance_valid(kblame):
			kblame.fear = 0.0
			Audio.play_at(KL4X.X[4][1], kblame.global_transform.origin + Vector3(0, 1.9, 0), world, 6.0, 1.0, 60.0)
			kblame.talk = KL4X.X[4][2]
		_shot(kb + mid * 5.0 + Vector3(0, 1.9, 0), kb + mid * 4.4 + Vector3(0, 1.8, 0), kb + Vector3(0, 1.6, 0), kb + Vector3(0, 1.8, 0), (t - 5.5) / 2.1)
	elif t < 9.6:
		var c = crew[0] if is_instance_valid(crew[0]) else null
		if c:
			c.wave = 1.0
			var cp = c.global_transform.origin
			var cf = -c.global_transform.basis.z
			cf.y = 0.0
			cf = cf.normalized()
			_shot(cp + cf * 4.0 + Vector3(0, 1.6, 0), cp + cf * 3.4 + Vector3(0, 1.6, 0), cp + Vector3(0, 1.5, 0), cp + Vector3(0, 1.6, 0), (t - 7.6) / 2.0)
	else:
		if _once("white"):
			world.flash(1.0)
			if is_instance_valid(crew[0]):
				crew[0].wave = 0.0
		if t > FINALE_LEN + 0.5:
			_scene_end()
