extends Node
## Global game state: settings, save data, level flow, input map. (Godot 3.6 / GLES2)

const LEVELS := ["0", "1", "2", "3", "35", "4"]
const INFO := {
	"0": {"title": "sector 0", "name": "the sahur hallways", "goal": "the missions open the door.  photos are points (f).  answer when he calls (q)."},
	"1": {"title": "sector 1", "name": "the key rooms", "goal": "the missions open the door.  photos are points (f).  they only move when nobody is looking: keep your torch on them."},
	"2": {"title": "sector 2", "name": "bliss", "goal": "it is friendly.  do the missions, then talk to it (e)."},
	"3": {"title": "sector 3", "name": "six seven", "goal": "the missions open the way out.  when it calls a number, the gates with that number sink.  never shout."},
	"4": {"title": "sector 4", "name": "jupiter", "goal": "help the 2011 crew: do what they ask over the radio.  the keys only move when no torch is on them."},
	"35": {"title": "sector 3.5", "name": "six seven ultra", "goal": "switch on the 4 anchors (e) to break its shield, then photograph its face (f).  when it calls a number, those slabs fall."},
}

var settings = {
	"sensitivity": 0.25,
	"volume": 0.8,
	"post": 1.0,
	"fisheye": 1.0,
	"motion_blur": 1.2,
	"brightness": 1.0,
	"fullscreen": false,
	"gfx": 1,  # 0 potato · 1 low · 2 high
	"name": "",
	"last_ip": "",
}

var current_level = "0"
var brain_cells = 100.0
var level_start_cells = 100.0
var furthest = 0
var checkpoint = 0          # the deepest sector door reached in an unfinished run (0: none)
var checkpoint_part = 0     # and how far into that sector (sector 4: the job the team was on)
var forced_seed = -1
var cache = {}   # shared resource cache for the static helper classes

const SETTINGS_PATH := "user://settings.cfg"
const SAVE_PATH := "user://save.cfg"

signal settings_changed

var _saved_keys = {}
var _mouse = Vector2.ZERO
var force_touch = false

## Safe graphics. A launch that dies before its menu has been on the screen a few seconds (a
## graphics driver that cannot take something new) leaves BOOT_PATH behind, saying how far it got;
## the next launch turns that part off on this machine for good (SAFE_PATH). The menu comes up
## in steps (menu_up), each one drawn for a while before the next:
##   "menu"  the hallway and the buttons. Died there: the world shaders lose their extras
##           (safe_gfx: the lens patterns, the flare's glow, the night lift), pictures in the
##           wardrobe (safe_preview); died there again: no wardrobe card on the menu (safe_card)
##   "card"  the wardrobe card (coins, your suit). Died there: the card only comes with the shop
##   "ward"  the card's 3d turntable. Died there: a picture instead
## "safe" on the command line turns everything off (Sahur (safe mode).bat on Windows). Every
## step is in the log (user://logs/godot.log), flushed line by line.
const BOOT_PATH := "user://booting"
const SAFE_PATH := "user://safe_graphics.cfg"
var safe_gfx = false
var safe_preview = false
var safe_card = false
var _boot = ""
var _guard = false


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	_setup_inputs()
	load_settings()
	if not _saved_keys.has("gfx"):
		settings.gfx = _guess_gfx()
	var args = []
	for a in OS.get_cmdline_args():
		args.append(a.trim_prefix("--"))
	if "potato" in args:
		settings.gfx = 0
	elif "low" in args:
		settings.gfx = 1
	elif "high" in args:
		settings.gfx = 2
	force_touch = "touch" in args
	if "server" in args:
		call_deferred("_boot_server", args)
	else:
		_boot_guard(args)
	print("sahur: gpu '%s' (%s) · %s · %s · %d cpus · screen %s · graphics %s%s" % [VisualServer.get_video_adapter_name(),
			VisualServer.get_video_adapter_vendor(), OS.get_video_driver_name(OS.get_current_video_driver()), OS.get_name(),
			OS.get_processor_count(), OS.get_screen_size(), ["potato", "low", "high"][int(settings.gfx)],
			(" · safe" if safe_gfx else "") + (" · flat wardrobe" if safe_preview else "") + (" · no card" if safe_card else "")])
	load_save()
	apply_settings()
	trace("game")


## Mouse motion in real window pixels. The root viewport reports it in ui units
## (scaled by the 2d stretch), so undo that scale here.
func _input(event: InputEvent) -> void:
	# On phones the touchscreen also fakes mouse motion: the touch controls own the camera there.
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and not _touch():
		var r = get_tree().root
		var k = float(r.size.x) / max(1.0, r.get_visible_rect().size.x)
		_mouse += event.relative * k


func _touch() -> bool:
	return force_touch or OS.has_feature("mobile")


func take_mouse() -> Vector2:
	var m = _mouse
	_mouse = Vector2.ZERO
	return m


## Headless dedicated server: ./sahur-server --main-pack Sahur.pck --server [--name=my-server]
func _boot_server(args: Array) -> void:
	var n = "sahur server"
	for a in args:
		if a.begins_with("name="):
			n = a.substr(5)
		elif a.begins_with("level=") and INFO.has(a.substr(6)):
			Net.level_id = a.substr(6)
		elif a.begins_with("part="):
			Net.cp_part = int(a.substr(5))        # (testing: start partway into that sector)
	if Net.host(n, true, "room" in args):
		get_tree().change_scene("res://scenes/server.tscn")
	else:
		print("[sahur-net] ", Net.last_error)
		get_tree().quit(1)


func _setup_inputs() -> void:
	var keys = {
		"move_forward": [KEY_W, KEY_UP, KEY_Z],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"crouch": [KEY_CONTROL, KEY_C],
		"interact": [KEY_E],
		"shout": [KEY_Q],
		"pause": [KEY_ESCAPE, KEY_P],
		"photo": [KEY_F],
		"item1": [KEY_1, KEY_G],
		"item2": [KEY_2, KEY_H],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev = InputEventKey.new()
			ev.physical_scancode = k
			InputMap.action_add_event(action, ev)
	# one dead zone for the sticks (a resting thumbstick is never quite at zero) and the touch
	# stick alike; the engine's default (half the push) would leave a stick pushed halfway idle
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		InputMap.action_set_deadzone(action, 0.2)
	# a controller (xbox layout): left stick walks, A jump, B crouch, X interact, Y shout,
	# RT / RB photo, start pause. The right stick looks (player.gd reads it).
	var pads = {
		"jump": [JOY_XBOX_A], "crouch": [JOY_XBOX_B, JOY_L3], "interact": [JOY_XBOX_X],
		"shout": [JOY_XBOX_Y, JOY_L], "photo": [JOY_R, JOY_R2], "pause": [JOY_START],
		"item1": [JOY_DPAD_LEFT], "item2": [JOY_DPAD_RIGHT],
	}
	for action in pads:
		for bi in pads[action]:
			var jb = InputEventJoypadButton.new()
			jb.button_index = bi
			InputMap.action_add_event(action, jb)
	for m in [["move_left", JOY_AXIS_0, -1.0], ["move_right", JOY_AXIS_0, 1.0], ["move_forward", JOY_AXIS_1, -1.0],
			["move_back", JOY_AXIS_1, 1.0], ["photo", JOY_AXIS_7, 1.0],
			["ui_up", JOY_AXIS_1, -1.0], ["ui_down", JOY_AXIS_1, 1.0], ["ui_left", JOY_AXIS_0, -1.0], ["ui_right", JOY_AXIS_0, 1.0]]:
		var jm = InputEventJoypadMotion.new()
		jm.axis = m[1]
		jm.axis_value = m[2]
		InputMap.action_add_event(m[0], jm)
	var lclick = InputEventMouseButton.new()
	lclick.button_index = BUTTON_LEFT
	InputMap.action_add_event("interact", lclick)
	var rclick = InputEventMouseButton.new()
	rclick.button_index = BUTTON_RIGHT
	InputMap.action_add_event("photo", rclick)


## The right stick of the first controller, dead zone taken out, gentle near the middle.
func joy_look() -> Vector2:
	var pads = Input.get_connected_joypads()
	if pads.empty():
		return Vector2.ZERO
	var v = Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_2), Input.get_joy_axis(pads[0], JOY_AXIS_3))
	var l = v.length()
	if l < 0.2:
		return Vector2.ZERO
	return v / l * pow(min((l - 0.2) / 0.8, 1.0), 1.6)


func has_pad() -> bool:
	return not Input.get_connected_joypads().empty()


# ------------------------------------------------------------------ safe graphics
func _boot_guard(args: Array) -> void:
	var cf = ConfigFile.new()
	if cf.load(SAFE_PATH) == OK:
		safe_gfx = bool(cf.get_value("safe", "shaders", false))
		safe_preview = bool(cf.get_value("safe", "preview", false))
		safe_card = bool(cf.get_value("safe", "card", false))
	if "safe" in args:
		safe_gfx = true
		safe_preview = true
		safe_card = true
	# exported games only (tests and the editor are killed half way all the time), or "bootguard"
	_guard = not OS.is_debug_build() or "bootguard" in args
	if not _guard:
		return
	var f = File.new()
	if f.file_exists(BOOT_PATH) and f.open(BOOT_PATH, File.READ) == OK:
		var was = f.get_as_text().strip_edges()
		f.close()
		printerr("sahur: the last launch stopped at '%s': safe graphics from now on" % was)
		if was == "ward":
			safe_preview = true
		elif was == "card":
			safe_card = true
			safe_preview = true
		else:
			if safe_gfx:
				safe_card = true      # safe shaders were not enough
			safe_gfx = true
			safe_preview = true
		cf.set_value("safe", "shaders", safe_gfx)
		cf.set_value("safe", "preview", safe_preview)
		cf.set_value("safe", "card", safe_card)
		cf.save(SAFE_PATH)
	boot_stage("menu")


## How far this launch has got (see BOOT_PATH); "" once it is safely past the risky part.
func boot_stage(stage: String) -> void:
	if not _guard or stage == _boot:
		return
	_boot = stage
	trace("stage '%s'" % stage)
	var d = Directory.new()
	if stage == "":
		d.remove(BOOT_PATH)
		return
	var f = File.new()
	if f.open(BOOT_PATH, File.WRITE) == OK:
		f.store_string(stage)
		f.close()


## The menu is on the screen: a few seconds of it, then the wardrobe card, then its turntable,
## each drawn for a while; then this launch is known to be fine. Without the guard (tests, the
## editor) and on later visits to the menu, all at once.
func menu_up(wardrobe) -> void:
	if not _guard or _boot != "menu":
		if is_instance_valid(wardrobe):
			if not safe_card:
				wardrobe.show_card()
			wardrobe.start_turntable()
		return
	yield(_settle(), "completed")
	if _boot != "menu":
		return
	if is_instance_valid(wardrobe) and not safe_card:
		boot_stage("card")
		wardrobe.show_card()
		yield(_settle(), "completed")
	if is_instance_valid(wardrobe) and wardrobe.turntable_wanted() and not safe_card:
		boot_stage("ward")
		wardrobe.start_turntable()
		yield(_settle(), "completed")
	boot_stage("")
	trace("ok")


## 30 frames really drawn and 3 s gone (on a slow driver the first frame alone can take seconds).
func _settle() -> void:
	var f0 = Engine.get_frames_drawn()
	var t0 = OS.get_ticks_msec()
	var first = true
	while Engine.get_frames_drawn() - f0 < 30 or OS.get_ticks_msec() - t0 < 3000:
		yield(get_tree(), "idle_frame")
		if first and Engine.get_frames_drawn() > f0:
			first = false
			trace("%s: first frame drawn" % _boot)


## A step of the launch, in the log (a crash leaves the last one there).
func trace(step: String) -> void:
	if _guard:
		print("sahur: boot · %s · %d ms" % [step, OS.get_ticks_msec()])


func _exit_tree() -> void:
	boot_stage("")      # closed on purpose, not a crash


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		boot_stage("")


# ------------------------------------------------------------------ settings
func load_settings() -> void:
	var cf = ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			if cf.has_section_key("settings", k):
				_saved_keys[k] = true
				settings[k] = cf.get_value("settings", k, settings[k])


## First launch: software GL and old integrated GPUs start on potato.
func _guess_gfx() -> int:
	var gpu = (VisualServer.get_video_adapter_name() + " " + VisualServer.get_video_adapter_vendor()).to_lower()
	for weak in ["llvmpipe", "softpipe", "swrast", "software", "gma", "gdi generic", "mobile intel", "intel(r) g", "sandybridge", "ironlake", "pineview", "i915", "radeon xpress", "geforce 6", "geforce 7", "mali-4", "videocore"]:
		if weak in gpu:
			return 0
	if OS.get_processor_count() <= 2:
		return 0
	return 1


func save_settings() -> void:
	var cf = ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


func apply_settings() -> void:
	var bus = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear2db(max(0.0001, float(settings.volume))))
	OS.window_fullscreen = bool(settings.fullscreen)
	emit_signal("settings_changed")


func set_setting(key: String, value) -> void:
	settings[key] = value
	apply_settings()
	save_settings()


# ------------------------------------------------------------------ save
func load_save() -> void:
	var cf = ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		furthest = cf.get_value("save", "furthest", 0)
		checkpoint = int(cf.get_value("save", "checkpoint", 0))
		checkpoint_part = int(cf.get_value("save", "checkpoint_part", 0))
		brain_cells = cf.get_value("save", "brain_cells", 100.0)


func write_save() -> void:
	var cf = ConfigFile.new()
	cf.set_value("save", "furthest", furthest)
	cf.set_value("save", "checkpoint", checkpoint)
	cf.set_value("save", "checkpoint_part", checkpoint_part)
	cf.set_value("save", "brain_cells", level_start_cells)
	cf.save(SAVE_PATH)


## The run got to sector i's door: that is where it can be picked up again.
func reached(i: int) -> void:
	if i > checkpoint and i < LEVELS.size():
		checkpoint = i
		checkpoint_part = 0
		write_save()


## Further into sector i (sector 4: job k started): a team sent back starts there again.
func reached_part(i: int, k: int) -> void:
	if i == checkpoint and k > checkpoint_part:
		checkpoint_part = k
		write_save()


## The run is over (somebody got out): nothing left to pick up.
func clear_checkpoint() -> void:
	if checkpoint != 0 or checkpoint_part != 0:
		checkpoint = 0
		checkpoint_part = 0
		write_save()


func has_save() -> bool:
	return furthest > 0


# ------------------------------------------------------------------ flow
func new_game() -> void:
	furthest = 0
	brain_cells = 100.0
	goto_level("0")


func continue_game() -> void:
	goto_level(LEVELS[int(clamp(furthest, 0, LEVELS.size() - 1))])


func goto_level(id: String) -> void:
	current_level = id
	level_start_cells = max(brain_cells, 50.0)
	brain_cells = level_start_cells
	var idx = LEVELS.find(id)
	if idx > furthest:
		furthest = idx
	write_save()
	get_tree().paused = false
	get_tree().change_scene("res://scenes/world.tscn")


func restart_level() -> void:
	brain_cells = level_start_cells
	get_tree().paused = false
	get_tree().change_scene("res://scenes/world.tscn")


func next_level() -> void:
	var idx = LEVELS.find(current_level)
	if idx < 0 or idx + 1 >= LEVELS.size():
		main_menu()
		return
	goto_level(LEVELS[idx + 1])


func finish_game() -> void:
	furthest = 0
	brain_cells = 100.0
	write_save()


func main_menu() -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene("res://scenes/menu.tscn")
