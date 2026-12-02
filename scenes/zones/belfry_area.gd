extends "res://scenes/zones/zone_area.gd"
## The Ascent, beyond the crossing (zone id "belfry"): one way, always up.
##
## A gorge between rock faces under arching roots opens onto a long straight stair cut into the
## rock. At its top, the Proving: a stone platform high on the rock, ringed by a parapet, warm
## braziers at its corners against a cold light from above. While the Grown-Together lives
## (progress "boss_done") it stands empty and its lift does not stir. Once it has fallen,
## stepping onto it wakes three waves of foes, one after another. When the last has fallen the
## square plate at its centre glows: standing on it, the hero is carried up into the sky
## through a gathering storm toward a vortex, and the plate docks into the floor of the
## Summit, a wide platform in the clouds whose red fires burn up as he arrives. There the
## hero's double waits (docs/double.md). When it falls, touching its body carries the hero
## into the Wastes (scenes/wastes).
##
## Local space: entry at the gorge mouth (y 0), the route runs toward -Z.

signal story(text: String)
signal boss_fight(on: bool)

const STAIR_FROM := Vector3(0.0, 0.0, -6.0)
const STAIR_RUN := 18.0
const ARENA_Y := 9.0
## The Proving: centre and half size.
const ARENA := Vector3(0.0, ARENA_Y, -37.0)
const ARENA_HALF := 12.0
## The physics layer of the stair head's hold (see _proving): only the waves' foes collide with it.
const WAVE_HOLD := 1 << 12
const PARAPET := 1.2
## The lift: a square plate at the Proving's centre, carried up to the Summit's floor.
const LIFT_HALF := 2.5
const LIFT_RISE := 40.0
const LIFT_SECONDS := 14.0
## How deep the railing sits in the plate while it is down (its tops just under the surface).
const RAIL_SUNK := -1.24
const SKY_Y := ARENA_Y + LIFT_RISE
const SUMMIT := Vector3(0.0, SKY_Y, -37.0)
const SUMMIT_HALF := 17.0
const DOUBLE_POST := Vector3(0.0, SKY_Y, -50.0)
const TOUCH_REACH := 2.2
## Below these the hero has fallen from a height.
const FALL_MARGIN := 7.0
const WASTES := "res://scenes/wastes/wastes.tscn"
const FireFx = preload("res://scenes/fx/fire_fx.gd")
const BASKET = preload("res://assets/environment/graveyard-kit/fire-basket.glb")
## The waves on the Proving, each [kind, x, z] about the platform's centre.
const WAVES := [
	[[&"husk", -7.0, -6.0], [&"husk", 7.0, -6.0], [&"husk", 0.0, -9.0], [&"spearman", 0.0, 8.0]],
	[[&"ghoul", -8.0, 4.0], [&"ghoul", 8.0, 4.0], [&"watchman", 0.0, -9.0], [&"shieldbearer", 0.0, 9.0]],
	[[&"brute", 0.0, -8.5], [&"hooker", -8.0, 6.0], [&"spearman", 8.0, 6.0], [&"husk", -8.0, -6.0], [&"husk", 8.0, -6.0]],
]

var double: CharacterBody3D
var fight := false
## &"idle" (waiting, the Proving not yet won or the plate unlit), &"ready", &"rising", &"docked".
var lift_state := &"idle"
var wave := -1
var tolling := false
var _lift: AnimatableBody3D
var _lift_glow: StandardMaterial3D
var _lift_rails: Array[CollisionShape3D] = []
## The plate's iron railing: sunk into the plate, it rises round the hero as the plate sets off
## and sinks again when it docks.
var _railing: Node3D
var _lift_t := 0.0
var _on_plate := 0.0
var _vortex: MeshInstance3D
var _vortex_mat: ShaderMaterial
var _red_fires: Array[Node3D] = []
var _prompt: Label3D
var _clock := 0.0


func _init() -> void:
	zone_id = "belfry"
	weather_preset = &"belfry"
	title = "THE ASCENT"
	bounds = AABB(Vector3(-24, -8, -60), Vector3(48, SKY_Y + 30.0, 62))
	load_distance = Vector2(130.0, 180.0)
	entry_local = Vector3(0, 0, -2.0)
	respawn_local = Vector3(0, 0, -2.0)


func _layout() -> void:
	var rock := stone()
	var root_color := material("root", Color(0.22, 0.17, 0.13))
	await pace()
	# The gorge: a level mouth between rock faces, roots arching overhead.
	box(Vector3(0, -0.5, -3.0), Vector3(7.0, 1.0, 6.0), rock)
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * 3.2, 2.5, -3.0), Vector3(1.0, 6.0, 6.0), rock)
	for k in 3:
		_root(Vector3(-3.0, 4.2 - k * 0.3, -1.0 - k * 2.0), Vector3(3.0, 4.6 - k * 0.2, -1.6 - k * 2.0), 0.22, root_color)
	await pace()
	# The stair: straight up the rock, walls either side, torches on them.
	stairs(STAIR_FROM, Vector3(0, 0, -1), STAIR_RUN, ARENA_Y, 4.0, 30, rock)
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * 2.5, ARENA_Y * 0.5 + 1.5, STAIR_FROM.z - STAIR_RUN * 0.5), Vector3(1.0, ARENA_Y + 3.0, STAIR_RUN), rock)
	for k in 3:
		var z := STAIR_FROM.z - 3.0 - k * 6.0
		var y := ARENA_Y * (3.0 + k * 6.0) / STAIR_RUN + 2.2
		for side: float in [-1.0, 1.0]:
			lamp(Vector3(side * 1.85, y, z), 1.6, 5.0, Color(1.0, 0.56, 0.24), &"torch", "StairTorch")
			var fire := Props.flames(0.45, 10, 0.06)
			_content.add_child(fire)
			fire.position = Vector3(side * 1.9, y - 0.2, z)
		await pace()
	_proving(rock)
	await pace()
	_summit(rock)
	await pace()
	_make_lift()
	_make_vortex()
	loop_sound("res://assets/audio/ambience/rain.ogg", Vector3(0, 2.0, -1.0), -8.0, 6.0)


## The Proving: the platform on the rock, its parapet, braziers and cold light.
func _proving(rock: Material) -> void:
	var flags := material("proving_flags", Color(0.34, 0.33, 0.32), 0.92)
	# The rock under it, so there is nothing to fall into beside the stair.
	box(ARENA + Vector3(0, -9.5, 0), Vector3(ARENA_HALF * 2.0 + 2.0, 19.0, ARENA_HALF * 2.0 + 2.0), rock)
	box(ARENA + Vector3(0, -0.25, 0), Vector3(ARENA_HALF * 2.0, 0.5, ARENA_HALF * 2.0), flags)
	var near := ARENA.z + ARENA_HALF
	var far := ARENA.z - ARENA_HALF
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * ARENA_HALF, ARENA_Y + PARAPET * 0.5, ARENA.z), Vector3(0.6, PARAPET, ARENA_HALF * 2.0), rock)
		# The near side leaves the stair's width open.
		box(Vector3(side * (ARENA_HALF + 2.0) * 0.5, ARENA_Y + PARAPET * 0.5, near), Vector3(ARENA_HALF - 2.0, PARAPET, 0.6), rock)
	box(Vector3(0, ARENA_Y + PARAPET * 0.5, far), Vector3(ARENA_HALF * 2.0, PARAPET, 0.6), rock)
	# Across the stair's head, a wall only the waves' foes meet: the hero walks through it, they
	# stay on the Proving and fight there.
	var hold := StaticBody3D.new()
	hold.name = "WaveHold"
	hold.collision_layer = WAVE_HOLD
	hold.collision_mask = 0
	_content.add_child(hold)
	var hold_shape := CollisionShape3D.new()
	var hold_box := BoxShape3D.new()
	hold_box.size = Vector3(4.4, 3.0, 0.6)
	hold_shape.shape = hold_box
	hold.add_child(hold_shape)
	hold.position = Vector3(0, ARENA_Y + 1.5, near - 0.3)
	# Warm braziers at the corners against a cold wash from above: the fight reads in both.
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := ARENA + Vector3(corner.x * (ARENA_HALF - 1.6), 0, corner.y * (ARENA_HALF - 1.6))
		box(at + Vector3(0, 0.5, 0), Vector3(0.8, 1.0, 0.8), rock)
		dress(at + Vector3(0, 1.0, 0), [{"kind": "campfire", "at": Vector3.ZERO, "lit": true, "camp": false}], 81 + int(corner.x * 3 + corner.y))
	cold_light(ARENA + Vector3(-6.0, 9.0, 4.0), 2.6, 18.0, Color(0.45, 0.6, 1.0))
	cold_light(ARENA + Vector3(6.0, 9.0, -4.0), 2.2, 18.0, Color(0.5, 0.55, 1.0))


## The Summit: a wide floor in the clouds with a square opening its lift docks into, a low
## wall round it, red fires that burn up as the hero arrives.
func _summit(rock: Material) -> void:
	var floor_mat := material("summit_floor", Color(0.16, 0.14, 0.15), 0.9)
	var opening := LIFT_HALF
	var half := SUMMIT_HALF
	# Four slabs round the opening.
	var strip := half - opening
	box(SUMMIT + Vector3(0, -0.5, -(opening + strip * 0.5)), Vector3(half * 2.0, 1.0, strip), floor_mat)
	box(SUMMIT + Vector3(0, -0.5, opening + strip * 0.5), Vector3(half * 2.0, 1.0, strip), floor_mat)
	for side: float in [-1.0, 1.0]:
		box(SUMMIT + Vector3(side * (opening + strip * 0.5), -0.5, 0), Vector3(strip, 1.0, opening * 2.0), floor_mat)
	# The underside tapers into rock, the platform hangs in the sky; a shaft runs up through the
	# rock under the opening, so the plate rises through it into the floor instead of through
	# solid stone.
	_ring(SUMMIT + Vector3(0, -3.0, 0), half * 0.8, opening + 0.35, 4.0, rock)
	_ring(SUMMIT + Vector3(0, -7.0, 0), half * 0.45, opening + 0.35, 4.0, rock)
	for side: float in [-1.0, 1.0]:
		box(SUMMIT + Vector3(side * half, PARAPET * 0.5, 0), Vector3(0.7, PARAPET, half * 2.0), rock)
		box(SUMMIT + Vector3(0, PARAPET * 0.5, side * half), Vector3(half * 2.0, PARAPET, 0.7), rock)
	# Bowls of red fire on black pillars round the edge, dark until the hero arrives.
	var black := material("summit_black", Color(0.07, 0.06, 0.07), 0.8)
	for k in 8:
		var angle := TAU * k / 8.0 + PI / 8.0
		var at := SUMMIT + Vector3(cos(angle), 0, sin(angle)) * (half - 1.6)
		box(at + Vector3(0, 1.1, 0), Vector3(0.8, 2.2, 0.8), black)
		var bowl := BASKET.instantiate() as Node3D
		_content.add_child(bowl)
		bowl.position = at + Vector3(0, 2.2, 0)
		bowl.scale = Vector3.ONE * 2.2
		var fire := FireFx.new()
		fire.name = "SummitFire%d" % k
		fire.palette = &"blood"
		fire.size = 1.5
		fire.light_energy = 12.0
		fire.light_range = 16.0
		fire.lit = false
		_content.add_child(fire)
		fire.position = at + Vector3(0, 2.2 + 0.9, 0)
		_red_fires.append(fire)
	# Black spikes of rock round the rim, leaning out, and a crown of taller ones far off.
	var rng := RandomNumberGenerator.new()
	rng.seed = 6661
	for k in 22:
		var angle := TAU * k / 22.0 + rng.randf_range(-0.08, 0.08)
		var r := half + rng.randf_range(0.6, 2.2)
		var tall := rng.randf_range(3.0, 7.5)
		var spike := box(SUMMIT + Vector3(cos(angle) * r, tall * 0.5 - 1.0, sin(angle) * r), Vector3(0.6, tall, 0.6), black, angle, false)
		spike.rotation = Vector3(rng.randf_range(-0.35, 0.35), angle, rng.randf_range(-0.35, 0.35))
	# Bones and skulls of those who came before, and cracks through the floor.
	for k in 6:
		var angle := TAU * k / 6.0 + 0.4
		dress(SUMMIT + Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(6.0, 12.0),
				[{"kind": "bones", "at": Vector3.ZERO, "radius": 1.0, "count": 7, "skulls": 2},
				{"kind": "cracks", "at": Vector3(1.2, 0, 0.6), "size": Vector2(2.4, 2.4), "count": 4}], 91 + k)


## The square plate at the Proving's centre: it carries the hero up a shaft through the rock and
## docks in the Summit's opening, its top flush with the floor. An iron railing rises out of it
## round him as it sets off and sinks back when it docks.
func _make_lift() -> void:
	_lift = AnimatableBody3D.new()
	_lift.name = "Lift"
	_lift.sync_to_physics = true
	_lift.collision_layer = 1
	_content.add_child(_lift)
	_lift.position = Vector3(ARENA.x, ARENA_Y, ARENA.z)
	var plate := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(LIFT_HALF * 2.0 - 0.05, 0.4, LIFT_HALF * 2.0 - 0.05)
	plate.shape = shape
	# Its top at the plate's origin: flush with the Proving's floor below and, docked, with the
	# Summit's floor round the opening (no lip to trip on).
	plate.position = Vector3(0, -0.2, 0)
	_lift.add_child(plate)
	var view := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = shape.size
	view.mesh = slab
	view.material_override = material("lift_stone", Color(0.3, 0.29, 0.31), 0.85)
	view.position = plate.position
	_lift.add_child(view)
	_lift_glow = StandardMaterial3D.new()
	_lift_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lift_glow.albedo_color = Color(0.1, 0.1, 0.12)
	for k in 4:
		var edge := MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(LIFT_HALF * 2.0, 0.04, 0.14) if k < 2 else Vector3(0.14, 0.04, LIFT_HALF * 2.0)
		edge.mesh = line
		edge.material_override = _lift_glow
		_lift.add_child(edge)
		var off := LIFT_HALF - 0.12
		edge.position = Vector3(0, 0.01, off * (1.0 if k == 0 else -1.0)) if k < 2 else Vector3(off * (1.0 if k == 2 else -1.0), 0.01, 0)
	# The rails: up only while it rises.
	for k in 4:
		var rail := CollisionShape3D.new()
		var bar := BoxShape3D.new()
		bar.size = Vector3(LIFT_HALF * 2.0, 1.4, 0.15) if k < 2 else Vector3(0.15, 1.4, LIFT_HALF * 2.0)
		rail.shape = bar
		rail.position = Vector3(0, 0.72, (LIFT_HALF - 0.08) * (1.0 if k == 0 else -1.0)) if k < 2 else Vector3((LIFT_HALF - 0.08) * (1.0 if k == 2 else -1.0), 0.72, 0)
		rail.disabled = true
		_lift.add_child(rail)
		_lift_rails.append(rail)
	_railing = Node3D.new()
	_railing.name = "Railing"
	_lift.add_child(_railing)
	var iron := _rail_mat()
	var reach := LIFT_HALF - 0.1
	# Posts at the corners and the middle of each side, a top rail and a lower one between them.
	for x: float in [-reach, 0.0, reach]:
		for z: float in [-reach, 0.0, reach]:
			if x == 0.0 and z == 0.0:
				continue
			_rail_part(Vector3(0.09, 1.15, 0.09), Vector3(x, 0.575, z), iron)
			_rail_part(Vector3(0.16, 0.08, 0.16), Vector3(x, 1.18, z), iron)
	for side: float in [-1.0, 1.0]:
		for y: float in [1.12, 0.57]:
			_rail_part(Vector3(reach * 2.0, 0.06, 0.06), Vector3(0, y, side * reach), iron)
			_rail_part(Vector3(0.06, 0.06, reach * 2.0), Vector3(side * reach, y, 0), iron)
	_railing.position.y = RAIL_SUNK
	_railing.visible = false
	_prompt = Label3D.new()
	_prompt.name = "TouchPrompt"
	_prompt.text = "E / A   Touch"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.visible = false
	_content.add_child(_prompt)


## The vortex over the Summit: the eclipse's violet turning in the storm clouds.
func _make_vortex() -> void:
	_vortex_mat = ShaderMaterial.new()
	_vortex_mat.shader = preload("res://scenes/expedition/gate/eclipse_portal.gdshader")
	_vortex_mat.set_shader_parameter(&"open_amount", 0.0)
	# Blood and black instead of the eclipse's violet.
	_vortex_mat.set_shader_parameter(&"bright", Color(0.85, 0.08, 0.05))
	_vortex_mat.set_shader_parameter(&"deep", Color(0.04, 0.0, 0.0))
	_vortex_mat.set_shader_parameter(&"ember", Color(1.0, 0.3, 0.1))
	_vortex = MeshInstance3D.new()
	_vortex.name = "Vortex"
	var quad := QuadMesh.new()
	quad.size = Vector2(46.0, 46.0)
	_vortex.mesh = quad
	_vortex.material_override = _vortex_mat
	_vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(_vortex)
	# Standing in the sky behind the Summit's far edge: seen from the rising plate and behind
	# the double as it waits.
	_vortex.position = SUMMIT + Vector3(0, 14.0, -SUMMIT_HALF - 22.0)
	_vortex.visible = false


## A square block of rock with a square shaft through its middle (four boxes; no collision).
func _rail_part(size: Vector3, at: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	_railing.add_child(part)


## Raises the railing out of the plate (up) or sinks it back in.
func _raise_railing(up: bool) -> void:
	if not is_instance_valid(_railing):
		return
	_railing.visible = true
	var tween := _railing.create_tween()
	tween.tween_property(_railing, ^"position:y", 0.0 if up else RAIL_SUNK, 0.7).set_trans(Tween.TRANS_SINE)
	if not up:
		tween.tween_callback(func() -> void: _railing.visible = false)


func _ring(center: Vector3, outer: float, inner: float, height: float, mat: Material) -> void:
	var wall := outer - inner
	for side: float in [-1.0, 1.0]:
		box(center + Vector3(0, 0, side * (inner + wall * 0.5)), Vector3(outer * 2.0, height, wall), mat, 0.0, false)
		box(center + Vector3(side * (inner + wall * 0.5), 0, 0), Vector3(wall, height, inner * 2.0), mat, 0.0, false)


func _rail_mat() -> StandardMaterial3D:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.15, 0.17)
	dark.roughness = 0.6
	return dark


func _root(from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var run := to - from
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.7
	mesh.bottom_radius = radius
	mesh.height = run.length()
	mesh.radial_segments = 6
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	_content.add_child(view)
	view.transform = Transform3D(Basis.looking_at(run.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5), (from + to) * 0.5)


func _warmup_samples(holder: Node3D) -> void:
	holder.add_child(Detail.dust(Vector3.ZERO, Vector3.ONE, 2))
	holder.add_child(Props.flames(0.55, 4, 0.07))
	var swirl := MeshInstance3D.new()
	swirl.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scenes/expedition/gate/eclipse_portal.gdshader")
	swirl.material_override = mat
	holder.add_child(swirl)


## Rock skin on the gorge's faces and flagstones on the Proving (worker thread when streamed).
func _detail_regions() -> Array:
	var rock := Color(0.27, 0.28, 0.25)
	var dressed := Color(0.25, 0.24, 0.23)
	var d: Detail = Detail.new(401)
	for side: float in [-1.0, 1.0]:
		d.rock_skin(Vector3(side * 2.7, 2.5, -3.0), Vector3(-side, 0, 0), 6.0, 6.0, 1.4, rock)
	d.flagstones(ARENA + Vector3(0, 0.01, 0), Vector2(ARENA_HALF - 0.6, ARENA_HALF - 0.6), Vector2(1.2, 0.9), dressed.darkened(0.05), 0.12)
	return [[d, "DetailProving"]]


func _detail_nodes() -> void:
	ambient(Detail.dust(ARENA + Vector3(0, 3.0, 0), Vector3(9.0, 2.5, 9.0), 36))


# ---------------------------------------------------------------- the Proving, the lift, the Summit

func _here() -> Vector3:
	return to_local(player.global_position) if is_instance_valid(player) else Vector3.INF


func on_proving() -> bool:
	var here := _here() - ARENA
	return absf(here.x) < ARENA_HALF and absf(here.z) < ARENA_HALF and here.y > -1.0 and here.y < 4.0


func on_summit() -> bool:
	var here := _here() - SUMMIT
	return absf(here.x) < SUMMIT_HALF and absf(here.z) < SUMMIT_HALF and here.y > -1.5


func on_plate() -> bool:
	if not is_instance_valid(_lift):
		return false
	var here := _here() - _lift.position
	return absf(here.x) < LIFT_HALF - 0.3 and absf(here.z) < LIFT_HALF - 0.3 and absf(here.y) < 1.2


## Foes of the waves still standing.
func wave_left() -> int:
	return enemies().filter(func(foe: Node) -> bool:
		return foe != double and foe.get_node("Combat").health > 0.0).size()


## A wave's foes climb out of the flagstones one after another (WAVE_STAGGER apart), each over
## WAVE_RISE seconds in a cloud of dust, as graves raise the dead: out of reach, unlockable and
## harmless until they stand.
const WAVE_RISE := 1.6
const WAVE_STAGGER := 0.45


func _spawn_wave(index: int) -> void:
	wave = index
	var k := 0
	for spec: Array in WAVES[index]:
		var at := ARENA + Vector3(spec[1], 0.05, spec[2])
		# Facing the platform's centre.
		var foe := spawn_foe(spec[0], at, atan2(float(spec[1]), float(spec[2])))
		if foe != null:
			# The whole Proving is theirs: no post to walk back to while the hero is on it, eyes on
			# all of it, and the stair's head holds them.
			foe.leash = 60.0
			foe.notice_distance = 30.0
			foe.collision_mask |= WAVE_HOLD
			_emerge(foe, WAVE_STAGGER * k)
			k += 1


func _emerge(foe: CharacterBody3D, delay: float) -> void:
	var rig := foe.get_node(^"Heading/Rig") as Node3D
	var lock := foe.get_node_or_null(^"LockPoint") as Node3D
	var layer := foe.collision_layer
	foe.ai_enabled = false
	foe.collision_layer = 0
	foe.remove_from_group(&"foes")
	if lock != null:
		lock.visible = false
	rig.position.y = -2.0
	rig.visible = false
	var fx := get_node_or_null(^"/root/RetroFX")
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	if not is_instance_valid(foe):
		return
	rig.visible = true
	if fx != null:
		fx.dust(foe.global_position, 16, 0.8)
	var tween := foe.create_tween()
	tween.tween_property(rig, ^"position:y", 0.0, WAVE_RISE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(WAVE_RISE * 0.5, false).timeout
	if fx != null and is_instance_valid(foe):
		fx.dust(foe.global_position, 10, 0.6)
	await tween.finished
	if not is_instance_valid(foe) or foe.get_node("Combat").health <= 0.0:
		return
	rig.position.y = 0.0
	foe.collision_layer = layer
	foe.add_to_group(&"foes")
	if lock != null:
		lock.visible = true
	foe.ai_enabled = active
	if foe.has_method(&"hold_attacks"):
		foe.hold_attacks(0.5)
	if foe.has_method(&"rouse"):
		foe.rouse()


## The Proving's waves, then the plate, the climb, the dock and the double.
func _tend_ascent(delta: float) -> void:
	var won: bool = progress.get("proving_done", false)
	if progress.get("boss_done", false) and not won:
		if wave < 0 and on_proving():
			_spawn_wave(0)
		elif wave >= 0 and wave_left() == 0:
			if wave + 1 < WAVES.size():
				_spawn_wave(wave + 1)
			else:
				progress["proving_done"] = true
	if progress.get("proving_done", false) and lift_state == &"idle":
		lift_state = &"ready"
	match lift_state:
		&"ready":
			_lift_glow.albedo_color = Color(0.55, 0.62, 1.0).lerp(Color(0.95, 0.97, 1.0), 0.5 + 0.5 * sin(_clock * 3.0))
			_on_plate = _on_plate + delta if on_plate() else 0.0
			if _on_plate > 0.8:
				_rise()
		&"rising":
			_lift_t = minf(1.0, _lift_t + delta / LIFT_SECONDS)
			var eased := _lift_t * _lift_t * (3.0 - 2.0 * _lift_t)
			_lift.position = Vector3(ARENA.x, ARENA_Y + LIFT_RISE * eased, ARENA.z)
			_vortex_mat.set_shader_parameter(&"open_amount", clampf(_lift_t * 1.4, 0.0, 1.0))
			_vortex.rotation.z += delta * 0.25
			if _lift_t >= 1.0:
				_dock()
		&"docked":
			_vortex.rotation.z += delta * 0.12
	# A fall from a height is death.
	var here := _here()
	if here != Vector3.INF:
		var combat := player.get_node_or_null(^"Combat")
		var high_fall := (lift_state == &"docked" and here.y < SKY_Y - FALL_MARGIN and absf(here.z - SUMMIT.z) < SUMMIT_HALF + 6.0)
		if high_fall and combat != null and combat.health > 0.0:
			combat.fall_to_death()


func _rise() -> void:
	lift_state = &"rising"
	_lift_t = 0.0
	for rail in _lift_rails:
		rail.disabled = false
	_raise_railing(true)
	_vortex.visible = true
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null:
		weather.set_preset(&"ruins")


func _dock() -> void:
	lift_state = &"docked"
	_lift.position = Vector3(ARENA.x, SKY_Y, ARENA.z)
	for rail in _lift_rails:
		rail.disabled = true
	_raise_railing(false)
	_lift_glow.albedo_color = Color(0.3, 0.08, 0.06)
	# The bowls catch one after another round the rim.
	for k in _red_fires.size():
		var fire := _red_fires[k]
		get_tree().create_timer(0.25 * k, false).timeout.connect(func() -> void:
			if is_instance_valid(fire):
				fire.kindle())
	_keep_double()
	if is_instance_valid(double) and not progress.get("double_done", false):
		fight = true
		double.set("ai_enabled", true)
		if double.has_method(&"_engage"):
			double.call(&"_engage")
		boss_fight.emit(true)


## The double waits on the Summit once the plate has docked, unless it has fallen.
func _keep_double() -> void:
	var wanted: bool = lift_state == &"docked" and progress.get("boss_done", false)
	if wanted and not is_instance_valid(double):
		double = spawn_foe(&"double", DOUBLE_POST, 0.0)
		if double != null:
			double.set_meta(&"top_bar", true)
			_light_double(double)
			double.get_node("Combat").defeated.connect(_on_double_down)
			if progress.get("double_done", false):
				# Fallen already (a reload of the zone): it lies where it fell.
				double.get_node("Combat").fall_to_death.call_deferred()
	if is_instance_valid(double):
		double.set("ai_enabled", fight and not progress.get("double_done", false))


## The double carries its own red: a light over its head and one low at its feet that go with it,
## so it stands out of the storm's dark wherever it fights.
func _light_double(body: Node3D) -> void:
	for spec: Array in [["DoubleCrown", Vector3(0, 2.6, 0.4), 5.0, 7.5], ["DoubleFeet", Vector3(0, 0.4, 0.8), 3.0, 4.5]]:
		var light := OmniLight3D.new()
		light.name = spec[0]
		light.light_color = Color(1.0, 0.16, 0.1)
		light.light_energy = spec[2]
		light.omni_range = spec[3]
		light.omni_attenuation = 1.1
		light.shadow_enabled = false
		body.add_child(light)
		light.position = spec[1]


func _on_double_down() -> void:
	progress["double_done"] = true
	fight = false
	boss_fight.emit(false)


func can_touch() -> bool:
	if tolling or not active or not progress.get("double_done", false) or not is_instance_valid(double):
		return false
	if not is_instance_valid(player):
		return false
	return player.global_position.distance_to(double.global_position) < TOUCH_REACH


## Touching the fallen double: a cold white, and the Wastes.
func touch() -> void:
	if not can_touch():
		return
	tolling = true
	player.set("can_fight", false)
	var fx := get_node_or_null(^"/root/RetroFX")
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if fx != null:
			fx.pass_through(Color(0.86, 0.9, 0.98), func() -> void: get_tree().change_scene_to_file(WASTES), 1.4)
		else:
			get_tree().change_scene_to_file(WASTES))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and can_touch():
		get_viewport().set_input_as_handled()
		touch()


func activate() -> void:
	super()
	_keep_double()


## A fall or a death sends the hero back to the gorge: the plate goes back down (the Proving
## stays won), the double waits for the next docking.
func reset_foes(paced: bool = false) -> void:
	double = null
	fight = false
	wave = -1
	if lift_state != &"idle":
		lift_state = &"idle"
		_lift_t = 0.0
		if is_instance_valid(_lift):
			_lift.position = Vector3(ARENA.x, ARENA_Y, ARENA.z)
			for rail in _lift_rails:
				rail.disabled = true
			if is_instance_valid(_railing):
				_railing.position.y = RAIL_SUNK
				_railing.visible = false
		for fire in _red_fires:
			fire.snuff()
		if is_instance_valid(_vortex):
			_vortex.visible = false
	await super(paced)


func _physics_process(delta: float) -> void:
	_clock += delta
	if not active or not prepared or not is_instance_valid(player):
		return
	_tend_ascent(delta)
	if is_instance_valid(_prompt):
		var show := can_touch()
		_prompt.visible = show
		if show:
			_prompt.position = to_local(double.global_position) + Vector3(0, 1.4, 0)
	var weather := get_node_or_null(^"/root/Weather")
	# Rain shows at the gorge mouth only, until the storm of the climb.
	if weather != null and lift_state == &"idle":
		weather.local_rain = 0.45 if _here().z > -7.0 else 0.0
