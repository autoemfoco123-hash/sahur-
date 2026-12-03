extends Control
## The wardrobe. On the menu's right: a card with your coins and your operative on a turntable
## (drag it to turn it), the button into the shop and, on Android, "watch an ad" for coins (the
## only place ads are: never during a match). The shop opens on the left: suits, torch lenses
## and the kit for the next run; the card previews whatever you pick.

signal opened
signal closed

const OperativeModel = preload("res://scripts/operative_model.gd")
const Skins = preload("res://scripts/skins.gd")

const TABS = [["skin", "suits"], ["torch", "lenses"], ["item", "kit"]]

var card: PanelContainer
var shop: PanelContainer
var coin_label: Label
var shop_coins: Label
var vp: Viewport
var hold: Control
var flat: TextureRect         # the suit's picture (portrait()): until the turntable is up, or instead of it
var lens: ColorRect
var lens_mat: ShaderMaterial
var stage: Spatial
var cam: Camera
var model: Spatial
var model_skin = ""
var name_label: Label
var tier_label: Label
var desc_label: Label
var wardrobe_btn: Button
var ad_btn: Button
var ad_note: Label
var double_btn: Button
var card_note: Label
var tab = "skin"
var tab_btns = {}
var list: VBoxContainer
var scroll: ScrollContainer
var sel = ""
var act_btn: Button
var act2_btn: Button
var kit_label: Label
var privacy_btn: Button
var color = Color(1.0, 0.78, 0.25)
var _yaw = 0.0
var _drag = false
var _storm_t = 2.0
var _sure = ""                # a purchase waiting for its second press
var _note_t = 0.0
var _rows: ButtonGroup


func _ready() -> void:
	UI.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = ButtonGroup.new()
	_build_card()
	card.visible = false          # Game.menu_up shows it once the menu is safely on the screen
	_build_shop()
	shop.visible = false
	Wallet.connect("changed", self, "_refresh")
	Wallet.connect("earned", self, "_on_earned")
	Ads.connect("reward_done", self, "_on_reward")
	Ads.connect("ad_closed", self, "_on_ad_closed")
	Ads.connect("status_changed", self, "_refresh")
	_preview()
	_refresh()


# ------------------------------------------------------------------ building
func _build_card() -> void:
	card = PanelContainer.new()
	var s = UI.box(Color(0.06, 0.06, 0.07, 0.74), 22)
	s.border_color = Color(1, 1, 1, 0.1)
	s.set_border_width_all(1)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	card.add_stylebox_override("panel", s)
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.margin_left = -372
	card.margin_right = -36
	card.margin_top = 56
	add_child(card)
	var v = VBoxContainer.new()
	v.add_constant_override("separation", 6)
	card.add_child(v)
	var h = HBoxContainer.new()
	h.add_constant_override("separation", 10)
	h.add_child(coin(22))
	coin_label = UI.label("0", 28, UI.AMBER, "light")
	h.add_child(coin_label)
	var cl = UI.label("coins", 15, UI.SOFT)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cl)
	v.add_child(h)
	# the turntable (its own little world, started by Game.menu_up once the menu is safely on
	# the screen) or the suit's picture, and over it (lenses tab) the torch on a wall
	hold = Control.new()
	hold.rect_min_size = Vector2(300, 290)
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hold)
	flat = TextureRect.new()
	UI.full_rect(flat)
	flat.expand = true
	flat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold.add_child(flat)
	lens = ColorRect.new()
	UI.full_rect(lens)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens_mat = ShaderMaterial.new()
	lens_mat.shader = load("res://scripts/lens_preview.shader")
	lens_mat.set_shader_param("aspect", 300.0 / 290.0)
	lens.material = lens_mat
	lens.visible = false
	hold.add_child(lens)
	name_label = UI.label("", 22, UI.WHITE, "light")
	v.add_child(name_label)
	tier_label = UI.label("", 13, UI.SOFT, "medium")
	v.add_child(tier_label)
	desc_label = UI.label("", 14, UI.SOFT)
	desc_label.autowrap = true
	desc_label.rect_min_size = Vector2(300, 0)
	v.add_child(desc_label)
	wardrobe_btn = _btn("wardrobe  ›", "open", [], 20)
	v.add_child(wardrobe_btn)
	ad_btn = _btn("watch an ad  ·  +%d coins" % Wallet.AD_COINS, "_watch", ["coins"], 17)
	v.add_child(ad_btn)
	double_btn = _btn("", "_watch", ["double"], 17)
	v.add_child(double_btn)
	ad_note = UI.label("", 12, UI.FAINT)
	v.add_child(ad_note)
	card_note = UI.label("", 14, UI.AMBER, "medium")
	card_note.autowrap = true
	card_note.rect_min_size = Vector2(300, 0)
	v.add_child(card_note)


## The card on the menu's right (coins, your suit). Where it once took the game down
## (Game.safe_card) it only comes with the shop.
func show_card() -> void:
	if card.visible:
		return
	card.visible = true
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.35)
	model_skin = ""
	_preview()


## The 3d turntable: not on potato, nor where it once took the game down (Game.safe_preview).
func turntable_wanted() -> bool:
	return not Game.safe_preview and not Mats.potato()


func start_turntable() -> void:
	if vp or not turntable_wanted() or not card.visible:
		return
	var vpc = ViewportContainer.new()
	UI.full_rect(vpc)
	vpc.stretch = true
	vpc.connect("gui_input", self, "_turn_input")
	hold.add_child(vpc)
	hold.move_child(vpc, flat.get_index() + 1)
	vp = Viewport.new()
	vp.size = Vector2(300, 290)
	vp.own_world = true
	vp.transparent_bg = true
	vp.usage = Viewport.USAGE_3D
	vpc.add_child(vp)
	_build_stage()
	model_skin = ""
	_preview()


func _build_stage() -> void:
	var w = Spatial.new()
	vp.add_child(w)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.56)
	env.ambient_light_energy = 0.5
	we.environment = env
	w.add_child(we)
	var key = DirectionalLight.new()
	key.light_energy = 1.35
	key.rotation_degrees = Vector3(-30, 25, 0)
	w.add_child(key)
	var fill = DirectionalLight.new()
	fill.light_energy = 0.35
	fill.light_color = Color(0.6, 0.7, 1.0)
	fill.rotation_degrees = Vector3(-10, -40, 0)
	w.add_child(fill)
	var rim = DirectionalLight.new()
	rim.light_energy = 0.55
	rim.light_color = Color(1.0, 0.8, 0.45)
	rim.rotation_degrees = Vector3(-15, 170, 0)
	w.add_child(rim)
	# the plinth: a dark disc with an amber edge
	var disc = MeshInstance.new()
	var cm = CylinderMesh.new()
	cm.top_radius = 0.62
	cm.bottom_radius = 0.66
	cm.height = 0.06
	cm.radial_segments = 40
	disc.mesh = cm
	disc.material_override = Mats.std(Color(0.06, 0.06, 0.065), 0.6)
	disc.translation = Vector3(0, -0.03, 0)
	w.add_child(disc)
	var ring = MeshInstance.new()
	var tm = CylinderMesh.new()
	tm.top_radius = 0.665
	tm.bottom_radius = 0.665
	tm.height = 0.012
	tm.radial_segments = 40
	ring.mesh = tm
	ring.material_override = Mats.glow(Color(1.0, 0.7, 0.25), 1.6)
	ring.translation = Vector3(0, -0.035, 0)
	w.add_child(ring)
	stage = Spatial.new()
	w.add_child(stage)
	cam = Camera.new()
	cam.fov = 34.0
	w.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.25, 3.85), Vector3(0, 1.03, 0), Vector3.UP)
	cam.current = true


func _build_shop() -> void:
	shop = PanelContainer.new()
	var s = UI.box(Color(0.08, 0.08, 0.09, 0.96), 22)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 18
	s.content_margin_bottom = 16
	shop.add_stylebox_override("panel", s)
	shop.rect_position = Vector2(70, 56)
	shop.rect_min_size = Vector2(560, 0)
	add_child(shop)
	var v = VBoxContainer.new()
	v.add_constant_override("separation", 9)
	shop.add_child(v)
	var head = HBoxContainer.new()
	head.add_constant_override("separation", 10)
	var t = UI.label("wardrobe", 32, UI.WHITE, "thin")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(coin(18))
	shop_coins = UI.label("0", 22, UI.AMBER, "light")
	shop_coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(shop_coins)
	v.add_child(head)
	var tabs = HBoxContainer.new()
	tabs.add_constant_override("separation", 6)
	var tg = ButtonGroup.new()
	for tt in TABS:
		var b = _btn(tt[1], "_tab", [tt[0]], 19)
		b.toggle_mode = true
		b.group = tg
		tab_btns[tt[0]] = b
		tabs.add_child(b)
	v.add_child(tabs)
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(516, 292)
	sc.scroll_horizontal_enabled = false
	v.add_child(sc)
	scroll = sc
	list = VBoxContainer.new()
	list.add_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	kit_label = UI.label("", 14, UI.AMBER, "medium")
	kit_label.autowrap = true
	kit_label.rect_min_size = Vector2(516, 0)
	v.add_child(kit_label)
	var acts = HBoxContainer.new()
	acts.add_constant_override("separation", 8)
	act_btn = _btn("", "_act", [], 20)
	acts.add_child(act_btn)
	act2_btn = _btn("", "_act2", [], 18)
	acts.add_child(act2_btn)
	v.add_child(acts)
	var foot = HBoxContainer.new()
	foot.add_constant_override("separation", 8)
	foot.add_child(_btn("‹ back", "close", [], 18))
	privacy_btn = _btn("ad privacy options", "_privacy", [], 15)
	foot.add_child(privacy_btn)
	v.add_child(foot)


## A coin: an amber disc with a darker rim.
static func coin(size: int) -> Control:
	var p = Panel.new()
	p.rect_min_size = Vector2(size, size)
	var s = StyleBoxFlat.new()
	s.bg_color = Color(1.0, 0.76, 0.22)
	s.border_color = Color(0.62, 0.42, 0.08)
	s.set_border_width_all(int(max(2, size / 7)))
	s.set_corner_radius_all(int(size / 2) + 1)
	s.anti_aliasing = true
	p.add_stylebox_override("panel", s)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _btn(text: String, method: String, binds := [], size := 20) -> Button:
	var b = UI.button(text, self, method, binds, size)
	b.add_stylebox_override("disabled", UI.box(Color(1, 1, 1, 0.0)))
	b.add_color_override("font_color_disabled", UI.FAINT)
	return b


# ------------------------------------------------------------------ open / close
func open() -> void:
	if shop.visible:
		return
	shop.visible = true
	wardrobe_btn.visible = false
	show_card()
	_tab(tab)
	tab_btns[tab].pressed = true
	emit_signal("opened")
	call_deferred("_focus")


func close() -> void:
	if not shop.visible:
		return
	shop.visible = false
	wardrobe_btn.visible = true
	_sure = ""
	sel = ""
	_preview()
	_refresh()
	if Game.safe_card:
		card.visible = false
	emit_signal("closed")


func is_open() -> bool:
	return shop.visible


func _focus() -> void:
	if Game.has_pad() and list.get_child_count() > 0:
		for b in list.get_children():
			if b.pressed:
				b.grab_focus()
				return
		list.get_child(0).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if shop.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_tree().set_input_as_handled()


# ------------------------------------------------------------------ the list
func _entries() -> Array:
	return Wallet.SKINS if tab == "skin" else (Wallet.TORCHES if tab == "torch" else Wallet.ITEMS)


func _tab(t: String) -> void:
	tab = t
	_sure = ""
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	for e in _entries():
		list.add_child(_row(e))
	if tab == "skin":
		sel = Wallet.skin
	elif tab == "torch":
		sel = Wallet.torch
	else:
		sel = Wallet.loadout[0] if not Wallet.loadout.empty() else Wallet.ITEMS[0].id
	_select(sel)
	if Game.has_pad():
		call_deferred("_focus")


func _row(e: Dictionary) -> Button:
	var b = Button.new()
	b.toggle_mode = true
	b.group = _rows
	b.rect_min_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.0)))
	b.add_stylebox_override("hover", UI.box(Color(1, 1, 1, 0.07)))
	b.add_stylebox_override("pressed", UI.focus_box())
	b.add_stylebox_override("focus", UI.box(Color(1, 1, 1, 0.12)))
	b.add_stylebox_override("hover_pressed", UI.focus_box())
	b.connect("pressed", self, "_select", [e.id])
	b.connect("pressed", Audio, "play", ["ui_click", -12.0])
	b.connect("focus_entered", self, "_select", [e.id])
	b.connect("mouse_entered", Audio, "play", ["ui_hover", -18.0])
	var h = HBoxContainer.new()
	UI.full_rect(h)
	h.margin_left = 16
	h.margin_right = -14
	h.add_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var dot = UI.label("●", 13, Wallet.TIERS.get(e.get("tier", ""), UI.AMBER), "medium")
	dot.valign = Label.VALIGN_CENTER
	dot.size_flags_vertical = Control.SIZE_FILL
	h.add_child(dot)
	var nm = UI.label(e.name + ("   · always on" if tab == "item" and not e.id in preload("res://scripts/items.gd").ACTIVE else ""), 18, UI.WHITE)
	nm.valign = Label.VALIGN_CENTER
	nm.size_flags_vertical = Control.SIZE_FILL
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	var st = UI.label("", 14, UI.SOFT, "medium")
	st.valign = Label.VALIGN_CENTER
	st.size_flags_vertical = Control.SIZE_FILL
	h.add_child(st)
	var c = coin(13)
	h.add_child(c)
	var pr = UI.label("", 16, UI.AMBER, "medium")
	pr.valign = Label.VALIGN_CENTER
	pr.size_flags_vertical = Control.SIZE_FILL
	h.add_child(pr)
	b.set_meta("id", e.id)
	b.set_meta("st", st)
	b.set_meta("coin", c)
	b.set_meta("pr", pr)
	_row_state(b)
	return b


## A row's right side: equipped / owned / the price (and for the kit: how many you have).
func _row_state(b: Button) -> void:
	var id = b.get_meta("id")
	var e = Wallet.entry(tab, id)
	var st: Label = b.get_meta("st")
	var pr: Label = b.get_meta("pr")
	var c: Control = b.get_meta("coin")
	b.pressed = id == sel
	if tab == "item":
		var n = int(Wallet.stock.get(id, 0))
		st.text = ("in your kit  ·  x%d" % n) if id in Wallet.loadout else ("x%d" % n if n > 0 else "")
		st.add_color_override("font_color", UI.GREEN if id in Wallet.loadout else UI.SOFT)
		pr.text = str(e.price)
		pr.add_color_override("font_color", UI.AMBER if Wallet.coins >= int(e.price) else UI.FAINT)
		c.visible = true
		return
	var on = (Wallet.skin if tab == "skin" else Wallet.torch) == id
	if Wallet.owns(tab, id):
		st.text = "equipped" if on else "owned"
		st.add_color_override("font_color", UI.GREEN if on else UI.SOFT)
		pr.text = ""
		c.visible = false
	else:
		st.text = ""
		pr.text = group(int(e.price))
		pr.add_color_override("font_color", UI.AMBER if Wallet.coins >= int(e.price) else UI.FAINT)
		c.visible = true


func _select(id: String) -> void:
	if id != sel:
		_sure = ""
	sel = id
	for b in list.get_children():
		if b.get_meta("id") == id:
			if not b.pressed:
				b.pressed = true
			call_deferred("_scroll_to", b)
	_preview()
	_actions()


func _scroll_to(b: Control) -> void:
	if is_instance_valid(b) and b.get_parent() == list:
		scroll.ensure_control_visible(b)


# ------------------------------------------------------------------ the card
## What the card shows: in the shop, the row you picked; otherwise you, as you are.
func _preview() -> void:
	var kind = tab if shop.visible and sel != "" else "skin"
	var id = sel if shop.visible and sel != "" else Wallet.skin
	var e = Wallet.entry(kind, id)
	if e.empty():
		kind = "skin"
		id = Wallet.skin
		e = Wallet.entry(kind, id)
	lens.visible = kind == "torch"
	if kind == "torch":
		lens_mat.set_shader_param("tint", Wallet.torch_color(id))
		lens_mat.set_shader_param("boost", 0.95)
		var g = Skins.gobo_tex(id)
		lens_mat.set_shader_param("gobo", g)
		lens_mat.set_shader_param("gobo_on", 1.0 if g else 0.0)
		lens_mat.set_shader_param("flick", 1.0 if id == "tape" else 0.0)
	else:
		_show_model(id if kind == "skin" else Wallet.skin)
	name_label.text = e.name
	var tier = e.get("tier", "")
	tier_label.text = (tier + ("   ·   " if tier != "" else "") + ("suit" if kind == "skin" else ("torch lens" if kind == "torch" else "for one run"))).to_lower()
	tier_label.add_color_override("font_color", Wallet.TIERS.get(tier, UI.SOFT))
	desc_label.text = e.get("desc", "")
	desc_label.visible = shop.visible


func _show_model(skin: String) -> void:
	if not card.visible:
		return
	if not vp:
		flat.texture = portrait(skin)
		flat.visible = true
		model_skin = skin
		return
	flat.visible = false
	if skin == model_skin and is_instance_valid(model):
		return
	if is_instance_valid(model):
		model.queue_free()
	model = OperativeModel.build(color, skin)
	stage.add_child(model)
	model_skin = skin
	# frame it: the tall ones (the log, the giant 67 head) step back
	var top = 1.85
	for n in _meshes(model):
		var bb: AABB = n.get_transformed_aabb()
		top = max(top, bb.end.y)
	top = min(top, 2.6)
	var mid = top * 0.5 + 0.02
	var dist = (top * 0.5 + 0.2) / tan(deg2rad(cam.fov * 0.5))
	cam.look_at_from_position(Vector3(0, mid + 0.22, dist), Vector3(0, mid, 0), Vector3.UP)
	_storm_t = 0.6


## A suit's picture, taken on the turntable (tools/skin_portraits.gd).
static func portrait(skin: String) -> Texture:
	for path in ["res://textures/skins/%s.png" % skin, "res://textures/skins/default.png"]:
		if ResourceLoader.exists(path):
			return load(path) as Texture
	return null


func _meshes(n: Node) -> Array:
	var out = []
	for c in n.get_children():
		if c is GeometryInstance and c.visible:
			out.append(c)
		out += _meshes(c)
	return out


## Your colour in the team (the lobby gives everyone one).
func set_color(c: Color) -> void:
	if c == color:
		return
	color = c
	model_skin = ""
	_preview()


func _turn_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == BUTTON_LEFT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		_yaw += e.relative.x * 0.012


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _drag:
		_yaw += delta * 0.45
	if is_instance_valid(model):
		model.rotation.y = PI + 0.35 + _yaw
	if model_skin == "storm" and not lens.visible and is_instance_valid(model):
		_storm_t -= delta
		if _storm_t <= 0.0:
			_storm_t = rand_range(2.5, 5.0)
			Skins.storm_flash(self)
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0:
			card_note.text = ""


# ------------------------------------------------------------------ buying
func _actions() -> void:
	var e = Wallet.entry(tab, sel)
	act2_btn.visible = false
	kit_label.visible = tab == "item"
	if e.empty():
		act_btn.visible = false
		return
	act_btn.visible = true
	act_btn.disabled = false
	var price = int(e.price)
	if tab == "item":
		var names = PoolStringArray()
		for id in Wallet.loadout:
			names.append(Wallet.entry("item", id).name)
		kit_label.text = "your kit for the next run (%d/%d):  %s" % [Wallet.loadout.size(), Wallet.MAX_ITEMS, names.join(",  ") if names.size() > 0 else "nothing yet"]
		if Wallet.coins >= price:
			act_btn.text = "buy one  ·  %d" % price
		else:
			act_btn.text = "you need %d more coins" % (price - Wallet.coins)
			act_btn.disabled = true
		var n = int(Wallet.stock.get(sel, 0))
		if sel in Wallet.loadout:
			act2_btn.visible = true
			act2_btn.text = "leave it home"
			act2_btn.disabled = false
		elif n > 0:
			act2_btn.visible = true
			act2_btn.disabled = Wallet.loadout.size() >= Wallet.MAX_ITEMS
			act2_btn.text = "kit is full (%d)" % Wallet.MAX_ITEMS if act2_btn.disabled else "take it into the next run"
		return
	if Wallet.owns(tab, sel):
		var on = (Wallet.skin if tab == "skin" else Wallet.torch) == sel
		act_btn.text = "equipped" if on else ("wear it" if tab == "skin" else "fit it")
		act_btn.disabled = on
	elif Wallet.coins < price:
		act_btn.text = "you need %s more coins" % group(price - Wallet.coins)
		act_btn.disabled = true
	elif _sure == sel:
		act_btn.text = "sure?  buy it for %s" % group(price)
	else:
		act_btn.text = "buy  ·  %s" % group(price)


func _act() -> void:
	var e = Wallet.entry(tab, sel)
	if e.empty():
		return
	if tab == "item":
		if Wallet.buy("item", sel):
			Audio.play("pickup", -6.0, 1.1)
			if Wallet.loadout.size() < Wallet.MAX_ITEMS and not sel in Wallet.loadout:
				Wallet.toggle_item(sel)
		return
	if Wallet.owns(tab, sel):
		Wallet.equip(tab, sel)
		Audio.play("ui_click", -6.0, 0.8)
		return
	if _sure != sel:
		_sure = sel
		_actions()
		return
	_sure = ""
	if Wallet.buy(tab, sel):
		Audio.play("pickup", -4.0, 0.9)
		Wallet.equip(tab, sel)
		_note("yours.  %s." % Wallet.entry(tab, sel).name)


func _act2() -> void:
	if tab == "item" and not Wallet.toggle_item(sel):
		_note("your kit holds %d items." % Wallet.MAX_ITEMS)


func _privacy() -> void:
	Ads.show_privacy()


# ------------------------------------------------------------------ ads (here only)
func _watch(purpose: String) -> void:
	if purpose == "coins" and Wallet.ads_left() <= 0:
		return
	if purpose == "double" and not Wallet.can_double():
		return
	if not Ads.show_rewarded(purpose):
		_note("no ad ready yet.  try again in a moment.")
	_refresh()


func _on_reward(purpose: String) -> void:
	if purpose == "coins":
		Wallet.ad_reward()
	elif purpose == "double":
		Wallet.double_last()


func _on_ad_closed(_purpose: String, rewarded: bool) -> void:
	if not rewarded:
		_note("the ad was closed early: no coins this time.")
	_refresh()


func _on_earned(amount: int, why: String) -> void:
	Audio.play("pickup", -4.0, 1.0)
	_note("+%d coins  ·  %s" % [amount, why])
	coin_label.modulate = Color(1.6, 1.4, 1.0)
	var tw = create_tween()
	tw.tween_property(coin_label, "modulate", Color.white, 0.8)


func _note(t: String) -> void:
	card_note.text = t
	_note_t = 4.0


func _refresh() -> void:
	if coin_label == null:
		return
	coin_label.text = group(Wallet.coins)
	shop_coins.text = group(Wallet.coins)
	var ads = Ads.available()
	ad_btn.visible = ads
	ad_note.visible = ads
	if ads:
		var left = Wallet.ads_left()
		ad_btn.disabled = left <= 0 or Ads.showing
		if left <= 0:
			ad_btn.text = "no more ads today"
		elif Ads.showing:
			ad_btn.text = "…"
		elif not Ads.loaded:
			ad_btn.text = "watch an ad  ·  loading…"
		else:
			ad_btn.text = "watch an ad  ·  +%d coins" % Wallet.AD_COINS
		ad_note.text = "%d left today  ·  never during a match" % left
	double_btn.visible = ads and Wallet.can_double()
	if double_btn.visible:
		double_btn.text = "watch an ad  ·  last run x2  (+%d)" % Wallet.last_run
		double_btn.disabled = Ads.showing
	privacy_btn.visible = Ads.privacy_required()
	for b in list.get_children():
		_row_state(b)
	if shop.visible:
		_actions()
		_preview()
	else:
		_preview()


## 12345 -> "12,345"
static func group(n: int) -> String:
	var s = str(abs(n))
	var out = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
