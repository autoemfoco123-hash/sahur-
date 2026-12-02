extends CanvasLayer
## A keyboard on the screen for a controller (an xbox has no keys). A on a text field opens it; the
## d-pad / left stick walks the keys, A types, X deletes, Y is a space, B or start (or "done") closes
## it and the field keeps what you typed. Its own layer, so the focus can't wander off to the menu.

const ROWS = ["1234567890", "qwertyuiop", "asdfghjkl.", "zxcvbnm-_:"]
const KEY = Vector2(58, 52)

var field: LineEdit = null
var root: Control
var preview: Label
var keys := {}
var _done_btn: Button


func _ready() -> void:
	layer = 95
	root = UI.full_rect(Control.new())
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	var dim = UI.full_rect(ColorRect.new())
	dim.color = Color(0, 0, 0, 0.74)
	root.add_child(dim)
	var center = UI.full_rect(CenterContainer.new())
	root.add_child(center)
	var panel = PanelContainer.new()
	var s = UI.box(Color(0.06, 0.06, 0.07, 0.97), 22)
	s.border_color = Color(1, 1, 1, 0.1)
	s.set_border_width_all(1)
	s.content_margin_left = 26
	s.content_margin_right = 26
	s.content_margin_top = 22
	s.content_margin_bottom = 20
	panel.add_stylebox_override("panel", s)
	center.add_child(panel)
	var col = VBoxContainer.new()
	col.add_constant_override("separation", 14)
	panel.add_child(col)
	preview = UI.label("", 30, UI.WHITE, "light", Label.ALIGN_CENTER)
	preview.rect_min_size = Vector2(KEY.x * 10 + 60, 0)
	col.add_child(preview)
	col.add_child(UI.bar(Color(1, 1, 1, 0.25), KEY.x * 10 + 60, 1))
	var grid = GridContainer.new()
	grid.columns = 10
	grid.add_constant_override("hseparation", 6)
	grid.add_constant_override("vseparation", 6)
	col.add_child(grid)
	for r in ROWS:
		for i in r.length():
			var ch = r[i]
			grid.add_child(_key(ch, "_type", [ch]))
	var bottom = HBoxContainer.new()
	bottom.add_constant_override("separation", 6)
	col.add_child(bottom)
	var sp = _key("space", "_type", [" "])
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)
	var del = _key("delete", "_back")
	del.rect_min_size.x = KEY.x * 2.2
	bottom.add_child(del)
	_done_btn = _key("done", "_close")
	_done_btn.rect_min_size.x = KEY.x * 2.2
	_done_btn.add_color_override("font_color", UI.AMBER)
	bottom.add_child(_done_btn)
	col.add_child(UI.label("a type  ·  x delete  ·  y space  ·  b done", 15, UI.FAINT, "light", Label.ALIGN_CENTER))


func _key(text: String, method: String, binds := []) -> Button:
	var b = UI.button(text, self, method, binds, 22)
	b.align = Button.ALIGN_CENTER
	b.rect_min_size = KEY
	b.add_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.06), 10))
	var f = UI.focus_box()
	f.border_width_left = 0
	f.border_width_bottom = 3
	f.bg_color = Color(1, 0.78, 0.25, 0.16)
	b.add_stylebox_override("focus", f)
	if text.length() == 1:
		keys[text] = b
	return b


func is_open() -> bool:
	return root.visible


func open(e: LineEdit) -> void:
	field = e
	root.visible = true
	_show_text()
	var start = "1" if e.has_meta("pad_digits") else "q"
	keys[start].grab_focus()


func _close() -> void:
	root.visible = false
	if field and is_instance_valid(field):
		field.caret_position = field.text.length()
		field.grab_focus()
		field.emit_signal("text_changed", field.text)
	field = null


func _type(ch: String) -> void:
	if not field or not is_instance_valid(field):
		return
	if field.max_length > 0 and field.text.length() >= field.max_length:
		Audio.play("ui_hover", -8.0)
		return
	if ch == " " and (field.text == "" or field.text.ends_with(" ")):
		return
	field.text += ch
	_show_text()


func _back() -> void:
	if field and is_instance_valid(field) and field.text != "":
		field.text = field.text.substr(0, field.text.length() - 1)
		_show_text()


func _show_text() -> void:
	if not field or not is_instance_valid(field):
		return
	preview.text = field.text + "_" if field.text != "" else field.placeholder_text
	preview.add_color_override("font_color", UI.WHITE if field.text != "" else UI.FAINT)


func _input(event: InputEvent) -> void:
	if not root.visible:
		# a on a text field (with a controller): open the keyboard for it
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_XBOX_A:
			var f = root.get_focus_owner()
			if f is LineEdit and f.is_visible_in_tree() and f.editable:
				open(f)
				get_tree().set_input_as_handled()
		return
	if field == null or not is_instance_valid(field) or not field.is_visible_in_tree():
		root.visible = false
		field = null
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_XBOX_X:
				_back()
			JOY_XBOX_Y:
				_type(" ")
			JOY_XBOX_B, JOY_START:
				_close()
			_:
				return
		Audio.play("ui_click", -12.0)
		get_tree().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		# a real keyboard plugged in still works while it's up
		if event.scancode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
			_close()
		elif event.scancode == KEY_BACKSPACE:
			_back()
		elif event.unicode >= 32 and event.unicode < 127:
			_type(char(event.unicode).to_lower())
		else:
			return
		get_tree().set_input_as_handled()
