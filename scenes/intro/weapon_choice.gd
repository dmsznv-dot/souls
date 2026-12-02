extends CanvasLayer
## The choice at the court's fire, after Anxiety falls apart (scenes/intro/court_prologue.gd):
## the hero, empty-handed, takes one of four weapons. Four tall gilded frames in a row; in each the
## weapon itself turns slowly (the very model the hero's rig puts in his hand, drawn into its own
## small low-resolution world, so it keeps the game's pixels), and under it its name, two scales
## (attack speed, strength) and its links: which presses of the light and heavy attack chain into
## what, named with the buttons of the device in use (scenes/ui/pad.gd).
## Left / right (stick, d-pad, arrows, mouse) to look, A / ✕ / E / Enter / click to take. The
## other weapons stay hidden for now (the dagger, the spear, the staff).
##
## Emits chosen with the weapon; the prologue arms the hero and raises the Gatekeeper.
## At a bonfire later (scenes/intro/fire_weapon.gd) keep is the weapon in hand: its frame has
## the focus first, and Esc / B / ○ leaves with it.

signal chosen(weapon: SoulsWeapon)

const RIG := preload("res://scenes/characters/duelist_rig.tscn")
## [weapon, name, links: [presses, what they do]]. Presses: L light, H heavy, "H+" heavy held.
## (The links are the weapons' own data: light_chain, combo_heavy, heavy, charge_time.)
const WEAPONS := [
	["res://scenes/combat/weapons/longsword.tres", "Классический меч", [
		["L L L", "два удара и укол"],
		["L H", "рассекающий удар"],
		["H", "выпад вперёд"],
	]],
	["res://scenes/combat/weapons/katana.tres", "Быстрый меч", [
		["L L L", "две дуги и широкий взмах"],
		["L H", "вихрь вокруг себя"],
		["H", "рывок с выхватом"],
	]],
	["res://scenes/combat/weapons/greatsword.tres", "Большой меч", [
		["L L", "два тяжёлых взмаха"],
		["L H", "рассечение, не сбить"],
		["H+", "заряженный удар"],
	]],
	["res://scenes/combat/weapons/hammer.tres", "Молот", [
		["L L", "второй удар не сбить"],
		["L H", "сокрушение с волной"],
		["H+", "удар оземь, волна"],
	]],
]
## The attack buttons per device (as in the pause menu's controls, scenes/ui/dev_menu.gd).
const BUTTONS := {
	&"pc": ["LMB", "R"],
	&"xbox": ["RB", "RT"],
	&"ps": ["R1", "R2"],
}
const GOLD := Color(0.97, 0.84, 0.52)
const GILT := Color(0.78, 0.6, 0.3)
const DULL := Color(0.42, 0.33, 0.2)
const INK := Color(0.035, 0.03, 0.04, 0.96)
const TEXT := Color(0.74, 0.71, 0.66)
const CARD := Vector2(256, 524)
## The weapon's little world: rendered this small, shown twice as large, nearest-filtered.
const VIEW := Vector2i(100, 128)
## Turns per second of the weapons on display.
const TURN := 0.55

var cards: Array[Button] = []
## The weapon carried now, when the choice can be left without changing it.
var keep: SoulsWeapon
var _done := false
var _stands: Array[Node3D] = []
var _links: Array[VBoxContainer] = []


func _ready() -> void:
	name = "WeaponChoice"
	layer = 40
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.012, 0.02, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 16)
	center.add_child(column)
	var title := Label.new()
	title.text = "Выбери оружие"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 32)
	title.add_theme_color_override(&"font_color", GOLD)
	column.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	column.add_child(row)
	var models := _models()
	var tallest := 0.0
	for model in models:
		tallest = maxf(tallest, _bounds(model).size.y)
	for i in WEAPONS.size():
		row.add_child(_card(i, models[i], tallest))
	if keep != null:
		# At a fire the choice can be left as it is (the label translates itself, buttons too).
		var hint := Label.new()
		hint.text = "Esc / B   Оставить как есть"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override(&"font_size", 16)
		hint.add_theme_color_override(&"font_color", TEXT)
		column.add_child(hint)
	for i in cards.size():
		cards[i].focus_neighbor_left = cards[posmod(i - 1, cards.size())].get_path()
		cards[i].focus_neighbor_right = cards[posmod(i + 1, cards.size())].get_path()
	_name_buttons()
	var pad := get_node_or_null(^"/root/Pad")
	if pad != null:
		pad.device_changed.connect(func(_device: StringName) -> void: _name_buttons())
	var first := 0
	if keep != null:
		for i in WEAPONS.size():
			if WEAPONS[i][0] == keep.resource_path:
				first = i
	cards[first].grab_focus.call_deferred()


func _process(delta: float) -> void:
	for i in _stands.size():
		var focused := cards[i].has_focus()
		_stands[i].rotate_y(TAU * TURN * delta * (1.0 if focused else 0.45))


## The four weapons as the hero's rig builds them, taken out of a rig that is never shown.
func _models() -> Array[Node3D]:
	var rig: Node3D = RIG.instantiate()
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	rig.visible = false
	add_child(rig)
	var models: Array[Node3D] = []
	for spec: Array in WEAPONS:
		rig.set_weapon(load(spec[0]) as SoulsWeapon)
		var model: Node3D = rig.get("_weapon_root")
		model.get_parent().remove_child(model)
		rig.set("_weapon_root", null)
		model.visible = true
		model.transform = Transform3D.IDENTITY
		models.append(model)
	rig.queue_free()
	return models


## A model's extent standing point up (the blade runs along -Z in the hand).
func _bounds(model: Node3D) -> AABB:
	var upright := Basis(Vector3.RIGHT, PI * 0.5)
	var box := AABB()
	var first := true
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (part as MeshInstance3D).mesh
		if mesh == null:
			continue
		var placed := Transform3D(upright, Vector3.ZERO) * (part as Node3D).transform * mesh.get_aabb()
		box = placed if first else box.merge(placed)
		first = false
	return box


func _card(index: int, model: Node3D, tallest: float) -> Button:
	var spec: Array = WEAPONS[index]
	var weapon := load(spec[0]) as SoulsWeapon
	var card := Button.new()
	card.name = "Card%d" % index
	card.custom_minimum_size = CARD
	card.focus_mode = Control.FOCUS_ALL
	for style: StringName in [&"normal", &"hover", &"focus", &"pressed", &"hover_pressed", &"disabled"]:
		card.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	card.draw.connect(func() -> void: _draw_frame(card))
	card.focus_entered.connect(card.queue_redraw)
	card.focus_exited.connect(card.queue_redraw)
	card.pressed.connect(func() -> void: choose(index))
	card.mouse_entered.connect(func() -> void: card.grab_focus())
	var inside := VBoxContainer.new()
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 20
	inside.offset_right = -20
	inside.offset_top = 18
	inside.offset_bottom = -16
	inside.add_theme_constant_override(&"separation", 6)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(inside)
	inside.add_child(_label(spec[1], GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	inside.add_child(_view(model, tallest))
	inside.add_child(_scale("Скорость", _speed(weapon)))
	inside.add_child(_scale("Сила", _strength(weapon)))
	inside.add_child(_divider())
	var links := VBoxContainer.new()
	links.add_theme_constant_override(&"separation", 2)
	links.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(links)
	_links.append(links)
	cards.append(card)
	return card


## The turning weapon: a little world of its own (the court is not in it), a camera fitted to the
## longest of the four, so their sizes read against each other.
func _view(model: Node3D, tallest: float) -> TextureRect:
	var port := SubViewport.new()
	port.size = VIEW
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_DISABLED
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(port)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.5, 0.46, 0.42)
	environment.ambient_light_energy = 0.45
	world.environment = environment
	port.add_child(world)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.86, 0.66)
	key.light_energy = 1.05
	key.rotation_degrees = Vector3(-30, -35, 0)
	port.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.62, 0.85)
	rim.light_energy = 0.8
	rim.rotation_degrees = Vector3(-10, 150, 0)
	port.add_child(rim)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = tallest * 0.98
	camera.position = Vector3(0, 0, 4)
	camera.current = true
	port.add_child(camera)
	var stand := Node3D.new()
	stand.name = "Stand"
	stand.rotation_degrees.x = -8.0
	port.add_child(stand)
	var turn := Node3D.new()
	stand.add_child(turn)
	var upright := Node3D.new()
	upright.rotation.x = PI * 0.5
	turn.add_child(upright)
	upright.add_child(model)
	model.position = -_bounds(model).get_center() * Basis(Vector3.RIGHT, PI * 0.5)
	_stands.append(turn)
	var picture := TextureRect.new()
	picture.texture = port.get_texture()
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.custom_minimum_size = Vector2(VIEW) * 2.0
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


func _label(text: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", 16)
	label.add_theme_color_override(&"font_color", color)
	# Translated once here (the links are rebuilt on a change of device, the rest is fixed).
	label.text = tr(text)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return label


func _scale(what: String, pips: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _label(what, TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size = Vector2(112, 0)
	line.add_child(label)
	for pip in 5:
		var mark := ColorRect.new()
		mark.custom_minimum_size = Vector2(12, 12)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.color = GOLD if pip < pips else Color(0.2, 0.17, 0.13)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(mark)
	return line


## Attack speed of 5, from how soon the first light blow lands (0.13 s fast sword .. 0.45 s hammer).
static func _speed(weapon: SoulsWeapon) -> int:
	return clampi(roundi(5.0 - (weapon.light(0).windup - 0.133) / 0.08), 1, 5)


## Strength of 5, from the light and heavy blows' damage together.
static func _strength(weapon: SoulsWeapon) -> int:
	return clampi(roundi((weapon.light(0).damage + weapon.heavy.damage) / 20.0), 1, 5)


func _divider() -> Control:
	var line := Control.new()
	line.custom_minimum_size = Vector2(0, 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void:
		var y := line.size.y * 0.5
		var middle := line.size.x * 0.5
		line.draw_rect(Rect2(8, y - 1, line.size.x - 16, 2), DULL)
		line.draw_colored_polygon(PackedVector2Array([Vector2(middle, y - 5), Vector2(middle + 5, y),
				Vector2(middle, y + 5), Vector2(middle - 5, y)]), GILT))
	return line


## The links, written with the attack buttons of the device in hand.
func _name_buttons() -> void:
	var pad := get_node_or_null(^"/root/Pad")
	var device: StringName = pad.device if pad != null else &"pc"
	var buttons: Array = (BUTTONS.get(device, BUTTONS[&"pc"]) as Array).map(func(button: String) -> String: return tr(button))
	for i in _links.size():
		for old in _links[i].get_children():
			old.queue_free()
		for link: Array in WEAPONS[i][2]:
			var presses: PackedStringArray = []
			for press: String in (link[0] as String).split(" "):
				match press:
					"L":
						presses.append(buttons[0])
					"H":
						presses.append(buttons[1])
					"H+":
						presses.append(tr("%s (держать)") % buttons[1])
			_links[i].add_child(_label(" + ".join(presses), GILT))
			var what := _label(link[1], TEXT)
			_links[i].add_child(what)


## The gilded frame: a double border, corner studs and a crest at the top; brighter on the one in
## focus, with a faint glow around it.
func _draw_frame(card: Button) -> void:
	var focused := card.has_focus()
	var outer := Rect2(Vector2.ZERO, card.size)
	var gold := GOLD if focused else GILT
	var inner_gold := GILT if focused else DULL
	if focused:
		card.draw_rect(outer.grow(4), Color(GOLD, 0.18), false, 4.0)
	card.draw_rect(outer, INK)
	card.draw_rect(outer.grow(-1), gold, false, 2.0)
	card.draw_rect(outer.grow(-7), inner_gold, false, 2.0)
	for corner in [outer.position, Vector2(outer.end.x, 0), Vector2(0, outer.end.y), outer.end]:
		var at: Vector2 = corner + Vector2(signf(card.size.x * 0.5 - corner.x), signf(card.size.y * 0.5 - corner.y)) * 4.0
		card.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6),
				at + Vector2(-6, 0)]), gold)
	var top := Vector2(card.size.x * 0.5, 1)
	card.draw_colored_polygon(PackedVector2Array([top + Vector2(-10, 0), top + Vector2(0, -7), top + Vector2(10, 0),
			top + Vector2(0, 7)]), gold)
	var bottom := Vector2(card.size.x * 0.5, card.size.y - 1)
	card.draw_colored_polygon(PackedVector2Array([bottom + Vector2(-10, 0), bottom + Vector2(0, -7),
			bottom + Vector2(10, 0), bottom + Vector2(0, 7)]), gold)


func _unhandled_input(event: InputEvent) -> void:
	if keep != null and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"roll")):
		get_viewport().set_input_as_handled()
		_leave()
		return
	# E / □ / X takes the focused card too, as anywhere else the hero acts on something.
	if event.is_action_pressed(&"interact") or event.is_action_pressed(&"jump"):
		var focused := get_viewport().gui_get_focus_owner()
		var index := cards.find(focused)
		if index >= 0:
			get_viewport().set_input_as_handled()
			choose(index)


## Takes weapon index (0 classic sword, 1 fast sword, 2 greatsword, 3 hammer).
func choose(index: int) -> void:
	if _done:
		return
	_done = true
	var weapon := load(WEAPONS[index][0]) as SoulsWeapon
	chosen.emit(weapon)
	queue_free()


## Leaves with the weapon in hand.
func _leave() -> void:
	if _done:
		return
	_done = true
	chosen.emit(keep)
	queue_free()
