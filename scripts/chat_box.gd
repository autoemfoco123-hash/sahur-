extends CanvasLayer
## Text chat while you play (multiplayer only), same quiet language as the hud (Godot 3).
## T or enter opens it, enter sends, esc closes. A controller: back / view opens it with the
## on-screen keyboard (pad_keyboard.gd), B or start sends. A phone: the "chat" button.
## While it is open you stand still: the keys are for typing.

const KEEP = 7            # lines on screen
const SHOW_S = 9.0        # how long a new line stays before it fades (while closed)

var world
var field: LineEdit
var _log: VBoxContainer
var _box: Control
var _hint: Label
var _lines = []           # [label, age]
var _open = false
var _pad = null           # the on-screen keyboard (controller)
var _pad_up = false


func _ready() -> void:
	layer = 62
	pause_mode = Node.PAUSE_MODE_PROCESS
	_box = Control.new()
	UI.full_rect(_box)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_log = VBoxContainer.new()
	_log.anchor_top = 0.42
	_log.anchor_bottom = 0.42
	_log.margin_left = 22
	_log.margin_right = 22 + 470
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.alignment = BoxContainer.ALIGN_END
	_log.add_constant_override("separation", 2)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_log)
	field = LineEdit.new()
	field.anchor_top = 0.42
	field.anchor_bottom = 0.42
	field.margin_left = 18
	field.margin_right = 18 + 470
	field.margin_top = 8
	field.margin_bottom = 8 + 40
	field.max_length = 120
	field.placeholder_text = "say something…   (enter)"
	field.add_font_override("font", UI.font("light", 18))
	field.add_color_override("font_color", UI.WHITE)
	field.add_stylebox_override("normal", UI.box(Color(0, 0, 0, 0.55), 10))
	field.add_stylebox_override("focus", UI.box(Color(0, 0, 0, 0.7), 10))
	field.caret_blink = true
	field.visible = false
	field.connect("text_entered", self, "_on_enter")
	_box.add_child(field)
	_hint = UI.label("", 12, UI.FAINT)
	_hint.anchor_top = 0.42
	_hint.anchor_bottom = 0.42
	_hint.margin_left = 24
	_hint.margin_top = 52
	_hint.visible = false
	_box.add_child(_hint)
	Net.connect("chat", self, "_on_chat")
	# what was said before you got here (the lobby): the last couple of lines
	var n = Net.chat_log.size()
	for i in range(max(0, n - 3), n):
		_add(Net.chat_log[i], true)


func is_open() -> bool:
	return _open


func _on_chat(t: String) -> void:
	if t == "":
		return
	_add(t, false)
	if not _open:
		Audio.play("ui_hover", -16.0, 1.4)


func _add(t: String, old: bool) -> void:
	var sys = t.begins_with("·")
	var l = UI.label("", 16, UI.FAINT if sys else UI.WHITE, "light" if sys else "medium")
	l.text = t
	l.autowrap = true
	l.rect_min_size = Vector2(470, 0)
	l.add_color_override("font_color_shadow", Color(0, 0, 0, 0.9))
	l.add_constant_override("shadow_offset_x", 1)
	l.add_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_child(l)
	_lines.append([l, SHOW_S - 2.0 if old else 0.0])
	while _lines.size() > KEEP:
		_lines[0][0].queue_free()
		_lines.pop_front()


func _process(delta: float) -> void:
	for e in _lines:
		e[1] += delta
		var a = 1.0 if _open else clamp((SHOW_S - e[1]) / 1.5, 0.0, 1.0)
		e[0].modulate.a = a
	if _open and not _allowed(true):
		close()
	# the controller keyboard was closed (B / start / done): send what is on it
	if _pad_up and _pad and not _pad.is_open():
		_pad_up = false
		_on_enter(field.text)


## Can the chat open now? (not paused, not in a note, not in the jumpscare)
func _allowed(staying := false) -> bool:
	if world == null or not Net.active() or world.paused or world.dying or world.completing:
		return false
	if world.hud and world.hud.note_open:
		return false
	if not staying and world.player and not world.my_out and not world.player.controls:
		return false
	return true


func _input(event: InputEvent) -> void:
	if _open:
		if event is InputEventKey and event.pressed and event.scancode == KEY_ESCAPE:
			close()
			get_tree().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_SELECT and not _pad_up:
			close()
			get_tree().set_input_as_handled()
		return
	if not _allowed():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.scancode in [KEY_T, KEY_ENTER, KEY_KP_ENTER]:
		open_chat()
		get_tree().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_SELECT:
		open_chat(true)
		get_tree().set_input_as_handled()


func open_chat(pad := false) -> void:
	if _open or not _allowed():
		return
	_open = true
	field.text = ""
	field.visible = true
	_hint.visible = true
	_hint.text = "b · send      back · close" if pad else "enter · send      esc · close"
	_log.margin_bottom = 0
	if world.player and not world.my_out:
		world.player.controls = false
		Input.action_release("crouch")
	field.call_deferred("grab_focus")
	if pad:
		if _pad == null:
			_pad = preload("res://scripts/pad_keyboard.gd").new()
			add_child(_pad)
		_pad.call_deferred("open", field)
		_pad_up = true


func close() -> void:
	if not _open:
		return
	_open = false
	field.release_focus()
	field.visible = false
	_hint.visible = false
	_pad_up = false
	if _pad and _pad.is_open():
		_pad._close()
	if world and world.player and not world.my_out and not world.dying and not world.completing and not world.paused \
			and not (world.hud and world.hud.note_open):
		world.player.controls = true
	if OS.has_feature("mobile"):
		OS.hide_virtual_keyboard()


func _on_enter(t: String) -> void:
	t = t.strip_edges()
	if t != "":
		Net.say(t)
	close()
