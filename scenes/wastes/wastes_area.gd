extends "res://scenes/zones/zone_area.gd"
## The Wastes: where the warden's ring leads. Flat grey ground under a fog that swallows
## everything past a few metres, and a road. Far down it a cold column of light stands in the
## fog, dim at first and clearer with every step. At its foot: a grave with a headstone that
## bears no name, and a small bench beside it. Walk any other way and the fog gives nothing
## back: past REACH from the grave the hero is held, and past the camera's reach the light is
## lost until he turns round.
##
## At the bench interact sits the hero down; he leans his sword against the headstone, the
## light swells to white, and the titles roll. Then the title screen; the run's save is gone.
##
## Local space: the hero arrives at the origin facing -Z; the grave is GRAVE.

signal story(text: String)

const SitPose = preload("res://scenes/characters/sit_pose.gd")
## Within the camera's 80 m: from the arrival the light is just in sight through the fog.
const GRAVE := Vector3(0.0, 0.0, -70.0)
const HEADSTONE := GRAVE + Vector3(0.0, 0.0, -1.3)
## The bench beside the grave, facing back down the road (+Z).
const BENCH := GRAVE + Vector3(1.35, 0.0, -1.05)
## Where the cold light falls: before the grave, by the bench, where the hero comes up.
const ARRIVAL_POOL := GRAVE + Vector3(0.8, 0.0, 0.9)
## The headstone's own render layer, left out of the cold light's mask.
const STONE_LAYER := 1 << 9
const SEAT_TOP := 0.42
const SIT_REACH := 1.8
## Beyond this distance from the grave the hero is held back (the fog has no other way out).
const REACH := 105.0
## The column: faint far off, clear near (by distance from the grave, metres).
const BEAM_FAR := 75.0
const BEAM_NEAR := 10.0
const COLD := Color(0.66, 0.82, 1.0)
const START_SCENE := "res://scenes/menu/title.tscn"
const TITLES := [
	["NIGHT GRAVE", 48],
	["", 40],
	["Animation", 16], ["Quaternius  ·  Universal Animation Library (CC0)", 20],
	["", 14],
	["Models", 16], ["Kenney  ·  Retro Fantasy, Furniture, Graveyard and Castle kits (CC0)", 20],
	["", 14],
	["Font", 16], ["Tiny5  ·  The Tiny5 Project Authors (SIL Open Font License 1.1)", 20],
	["", 14],
	["Sound and music", 16], ["Synthesized in code", 20],
	["", 14],
	["Made with", 16], ["Godot Engine", 20],
	["", 40],
	["Thank you.", 26],
]

var seated := false
var _prompt: Label3D
var _beam: MeshInstance3D
var _beam_core: MeshInstance3D
var _clock := 0.0
var _sit_drop := 0.37


func _init() -> void:
	zone_id = "wastes"
	weather_preset = &"wastes"
	title = "THE WASTES"
	bounds = AABB(Vector3(-130, -5, -190), Vector3(260, 50, 240))
	entry_local = Vector3(0, 0.05, 0)
	respawn_local = Vector3(0, 0.05, 0)
	load_distance = Vector2(400.0, 500.0)


func _layout() -> void:
	var ash := material("wastes_ash", Color(0.2, 0.2, 0.21), 0.95)
	box(Vector3(GRAVE.x, -0.5, GRAVE.z), Vector3(260, 1.0, 260), ash)
	await pace()
	_road()
	await pace()
	# Low tufts and stones with no collision: the eye has something to pass, nothing to reach.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301
	var tuft := material("wastes_tuft", Color(0.42, 0.41, 0.36), 0.95)
	var rock := material("wastes_rock", Color(0.27, 0.27, 0.29), 0.9)
	for i in 360:
		var at := Vector3(rng.randf_range(-110, 110), 0.0, rng.randf_range(-175, 35))
		if absf(at.x - _road_x(at.z)) < 2.2 or Vector2(at.x - GRAVE.x, at.z - GRAVE.z).length() < 5.0:
			continue
		if i % 3 == 0:
			var size := Vector3(rng.randf_range(0.3, 0.9), rng.randf_range(0.15, 0.5), rng.randf_range(0.3, 0.8))
			box(at + Vector3(0, size.y * 0.3, 0), size, rock, rng.randf() * TAU, false)
		else:
			box(at + Vector3(0, 0.12, 0), Vector3(0.06, rng.randf_range(0.15, 0.45), 0.06), tuft, rng.randf() * TAU, false)
		if i % 60 == 0:
			await pace()
	_grave()
	_column()


## Where the road runs at a given depth: a slow bend, straight into the grave at the end.
func _road_x(z: float) -> float:
	var t := clampf(z / GRAVE.z, 0.0, 1.0)
	return sin(t * PI * 1.3) * 3.0 * (1.0 - smoothstep(0.75, 1.0, t))


## A worn track of packed earth from the arrival to the grave, stones along its edges.
func _road() -> void:
	var track := material("wastes_track", Color(0.25, 0.235, 0.22), 0.95)
	var edge := material("wastes_edge", Color(0.3, 0.3, 0.31), 0.9)
	var steps := 24
	for k in steps:
		var z0 := GRAVE.z * k / steps + 4.0
		var z1 := GRAVE.z * (k + 1) / steps + 4.0
		var a := Vector3(_road_x(z0), 0.012, z0)
		var b := Vector3(_road_x(z1), 0.012, z1)
		var yaw := atan2(b.x - a.x, b.z - a.z)
		box((a + b) * 0.5, Vector3(2.0, 0.02, a.distance_to(b) + 0.2), track, yaw, false)
		if k % 2 == 0:
			for side: float in [-1.15, 1.15]:
				var across := Vector3(cos(yaw), 0, -sin(yaw)) * side
				box(a + across + Vector3(0, 0.06, 0), Vector3(0.28, 0.12, 0.22), edge, yaw + k, false)


func _grave() -> void:
	var earth := material("wastes_earth", Color(0.2, 0.17, 0.14), 0.95)
	var granite := material("wastes_headstone", Color(0.4, 0.41, 0.43), 0.85)
	var wood_dark := material("wastes_wood", Color(0.26, 0.19, 0.13), 0.9)
	# The mound before the stone, and the stone itself: rounded top, no name.
	box(GRAVE + Vector3(0, 0.12, -0.1), Vector3(0.9, 0.24, 1.9), earth)
	# The stone stays in the dark: it is drawn on its own layer, which the cold light leaves out.
	for view: MeshInstance3D in [box(HEADSTONE + Vector3(0, 0.42, 0), Vector3(0.62, 0.84, 0.14), granite),
			box(HEADSTONE + Vector3(0, 0.88, 0), Vector3(0.46, 0.1, 0.14), granite, 0.0, false),
			box(HEADSTONE + Vector3(0, 0.03, 0.05), Vector3(0.8, 0.06, 0.3), granite, 0.0, false)]:
		if view != null:
			view.layers = STONE_LAYER
	# The bench: a plank on two legs, along the road's line.
	box(BENCH + Vector3(0, SEAT_TOP - 0.035, 0), Vector3(1.0, 0.07, 0.36), wood_dark)
	for side: float in [-0.4, 0.4]:
		box(BENCH + Vector3(side, (SEAT_TOP - 0.07) * 0.5, 0), Vector3(0.08, SEAT_TOP - 0.07, 0.3), wood_dark)
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.text = "E / A   Sit"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.visible = false
	_content.add_child(_prompt)
	_prompt.position = BENCH + Vector3(0, 1.4, 0)


## The cold column over the grave: a wide soft glow and a narrow core, both drawn through the
## fog and faded by script with distance, so they come out of the murk as the hero nears.
func _column() -> void:
	_beam = _glow_quad("Beam", Vector2(7.0, 44.0), 0.95)
	_beam_core = _glow_quad("BeamCore", Vector2(1.2, 44.0), 0.6)
	# The light falls where the hero comes to: the ground before the grave and the bench, from
	# straight above; the column stays over the grave, but the stone itself is left unlit.
	var pool := SpotLight3D.new()
	pool.name = "GraveLight"
	pool.light_color = COLD
	pool.light_energy = 2.4
	pool.spot_range = 9.0
	pool.spot_angle = 30.0
	pool.spot_angle_attenuation = 1.6
	pool.spot_attenuation = 0.6
	pool.light_cull_mask = 0xFFFFF & ~STONE_LAYER
	pool.shadow_enabled = false
	_content.add_child(pool)
	pool.position = ARRIVAL_POOL + Vector3(0, 5.5, 0)
	pool.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	# And on the ground there, a soft round of the same light, so the place reads through the fog.
	var round := QuadMesh.new()
	round.size = Vector2(5.2, 5.2)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.albedo_color = Color(COLD, 0.4)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.55, Color(1, 1, 1, 0.45))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	shine.albedo_texture = texture
	var ground := MeshInstance3D.new()
	ground.name = "LightPool"
	ground.mesh = round
	ground.material_override = shine
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(ground)
	ground.position = ARRIVAL_POOL + Vector3(0, 0.03, 0)
	ground.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


func _glow_quad(node_name: String, size: Vector2, reach: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	shine.disable_fog = true
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	shine.albedo_color = Color(COLD, 0.0)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.4, Color(1, 1, 1, 0.4))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.97)
	texture.fill_to = Vector2(0.5 + 0.5 * reach, 0.97)
	texture.width = 64
	texture.height = 256
	shine.albedo_texture = texture
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	mesh.mesh = quad
	mesh.material_override = shine
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(mesh)
	mesh.position = GRAVE + Vector3(0, size.y * 0.5 - 0.6, -0.6)
	return mesh


## The fog closes in: dark, dense, low under a grey sky.
func activate() -> void:
	super()
	var world: WorldEnvironment = null
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		world = node
	if world != null and world.environment != null:
		var env: Environment = world.environment
		env.fog_enabled = true
		env.fog_light_color = Color(0.13, 0.135, 0.15)
		env.fog_light_energy = 1.0
		env.fog_density = 0.09
		env.fog_sky_affect = 1.0
		env.fog_height_density = 0.0
		env.fog_aerial_perspective = 0.0


func distance_to_grave() -> float:
	if not is_instance_valid(player):
		return INF
	var here := to_local(player.global_position)
	return Vector2(here.x - GRAVE.x, here.z - GRAVE.z).length()


## How clear the column is from where the hero stands: 0 (lost in the murk) to 1.
func beam_clarity() -> float:
	return 1.0 - smoothstep(BEAM_NEAR, BEAM_FAR, distance_to_grave())


func can_sit() -> bool:
	if seated or not active or not is_instance_valid(player):
		return false
	var here := to_local(player.global_position) - BENCH
	return Vector2(here.x, here.z).length() < SIT_REACH and absf(here.y) < 1.0


func _physics_process(delta: float) -> void:
	_clock += delta
	if not active or not prepared or not is_instance_valid(player):
		return
	var distance := distance_to_grave()
	# Every way but the light's leads back into the fog.
	if distance > REACH and not seated:
		var here := to_local(player.global_position)
		var flat := Vector2(here.x - GRAVE.x, here.z - GRAVE.z).normalized() * REACH
		player.global_position = to_global(Vector3(GRAVE.x + flat.x, here.y, GRAVE.z + flat.y))
	var clear := beam_clarity()
	var breathe := 0.92 + 0.08 * sin(_clock * 0.6)
	if is_instance_valid(_beam):
		(_beam.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.05, 0.42, clear) * breathe
		(_beam_core.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.06, 0.75, clear) * breathe
	if is_instance_valid(_prompt):
		_prompt.visible = can_sit()
	if seated:
		_hold_seat(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and can_sit():
		get_viewport().set_input_as_handled()
		sit_down()


## The end: he sits on the bench beside his own grave, facing back down the road, leans his
## sword against the headstone; the cold light swells to white and the titles roll.
func sit_down() -> void:
	if seated:
		return
	seated = true
	_prompt.visible = false
	player.set("can_fight", false)
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	var scale_y: float = (player.get_node("Heading/Rig") as Node3D).global_basis.get_scale().y
	_sit_drop = maxf(0.0, (0.8 * scale_y - (SEAT_TOP + 0.04)) / scale_y)
	player.global_position = to_global(BENCH + Vector3(0, 0.0, 0.1))
	(player.get_node("Heading") as Node3D).global_rotation.y = global_rotation.y + PI
	player.reset_physics_interpolation()
	# A still camera down the road: the hero on the bench, the stone, the column over them.
	var shot := Camera3D.new()
	shot.name = "EndShot"
	shot.fov = 50.0
	shot.far = 120.0
	_content.add_child(shot)
	shot.position = BENCH + Vector3(-1.4, 1.5, 5.2)
	shot.look_at(to_global(GRAVE + Vector3(0.5, 1.6, -1.0)), Vector3.UP)
	shot.current = true
	var hud := get_tree().current_scene.get_node_or_null(^"Interface") if get_tree().current_scene != null else null
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var tween := create_tween()
	tween.tween_interval(1.4)
	tween.tween_callback(lean_sword)
	tween.tween_interval(2.2)
	tween.tween_callback(_swell)


## Holds the seated pose each tick (the body's own physics is stopped).
func _hold_seat(delta: float) -> void:
	var rig: Node3D = player.get_node_or_null(^"Heading/Rig")
	if rig == null:
		return
	rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, delta)
	SitPose.apply(rig.get("skeleton"), _sit_drop, 0.3)


## The sword leaves the hand and leans against the headstone: point in the ground at the
## stone's foot, grip against its shoulder.
func lean_sword() -> void:
	var rig: Node3D = player.get_node_or_null(^"Heading/Rig")
	if rig == null:
		return
	var sword: Node3D = rig.get("_weapon_root")
	if sword == null:
		return
	var segment: PackedVector3Array = rig.blade_segment()
	if segment.size() != 2:
		return
	var tip := to_global(HEADSTONE + Vector3(0.62, 0.0, 0.2))
	var grip := to_global(HEADSTONE + Vector3(0.34, 0.86, 0.1))
	var along := (segment[1] - segment[0]).normalized()
	var wanted := (tip - grip).normalized()
	var turn := Basis(Quaternion(along, wanted))
	var held := sword.global_transform
	sword.reparent(_content)
	sword.global_transform = Transform3D(turn * held.basis, grip + turn * (held.origin - segment[0]))
	sword.set_meta(&"leaning", true)


## The column swells and the screen goes white, then the titles rise through it.
func _swell() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Titles"
	layer.layer = 50
	add_child(layer)
	var veil := ColorRect.new()
	veil.name = "Veil"
	veil.color = Color(0.86, 0.92, 1.0, 0.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)
	var roll := VBoxContainer.new()
	roll.name = "Roll"
	roll.alignment = BoxContainer.ALIGNMENT_BEGIN
	roll.set_anchors_preset(Control.PRESET_FULL_RECT)
	roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll.modulate.a = 0.0
	layer.add_child(roll)
	for entry: Array in TITLES:
		var line := Label.new()
		line.text = String(entry[0])
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_font_size_override(&"font_size", int(entry[1]))
		line.add_theme_color_override(&"font_color", Color(0.86, 0.9, 0.96))
		if line.text.is_empty():
			line.custom_minimum_size.y = float(entry[1])
		roll.add_child(line)
	var height := get_viewport().get_visible_rect().size.y
	roll.position.y = height
	var tween := create_tween()
	for node: MeshInstance3D in [_beam, _beam_core]:
		tween.parallel().tween_property(node, ^"scale", Vector3(2.2, 1.0, 1.0), 3.0).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(veil, ^"color:a", 1.0, 3.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(veil, ^"color", Color(0.04, 0.045, 0.06, 1.0), 3.0)
	tween.tween_property(roll, ^"modulate:a", 1.0, 0.1)
	tween.tween_property(roll, ^"position:y", -height * 0.9, 22.0)
	tween.tween_property(roll, ^"modulate:a", 0.0, 1.5)
	tween.tween_callback(func() -> void:
		# The road walked to its end: the save goes with it, the title waits for a new one.
		preload("res://scenes/game/run.gd").erase()
		get_tree().change_scene_to_file(START_SCENE))
