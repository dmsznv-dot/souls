extends Node3D
## The Grown-Together: several dead bodies grown into one. The main body is a husk half again
## as tall as a man; out of its right shoulder grows a second husk, reaching; out of its back a
## third, upside down, its legs still walking in the air; from its hip hangs a fourth. Each is
## the same jointed rig as the husks in the streets, animated by the same clips: the main body
## strikes with mocap blows, the others writhe in their own rhythms and join its strikes.
## Where they meet, swollen grey flesh and wounds.
##
## The main body's claws are the blade: blade_segment() is its right hand, so the blow on
## screen is the blow that lands. The interface the body controller and the combatant use:
## apply_motion, track_velocity, guard_up, absorb, blade_segment, tint, set_weapon; lie_down()
## and wake() keep it in its pile by the fountain until the fight.

const Props = preload("res://scenes/forest/forest_props.gd")
const DUELIST = preload("res://scenes/characters/duelist_rig.tscn")
const CLAWS = preload("res://scenes/combat/weapons/husk_claws.tres")

const CORE_SCALE := 1.7
const SKIN := Color(0.34, 0.33, 0.29)
const WOUND := Color(0.34, 0.1, 0.08)
## The clip each boss move plays on the main body.
const CORE_CLIPS := {
	&"grown_sweep": &"melee_hook", &"grown_double_a": &"zombie_scratch", &"grown_double_b": &"punch_cross",
	&"grown_slam": &"slam", &"grown_spin": &"melee_hook", &"grown_step": &"zombie_scratch", &"boss_phase": &"stagger",
}
## Grown bodies: [joint of the main body, offset, euler degrees, scale, legs, rhythm].
## rhythm: &"reach" claws at the air (and joins the double blow), &"walk" walks on nothing,
## &"hang" lolls and twitches.
const GRAFTS := {
	&"shoulder": [&"Chest", Vector3(0.26, 0.16, 0.0), Vector3(0, -25, -55), 0.72, false, &"reach"],
	&"left": [&"Chest", Vector3(-0.24, 0.1, -0.04), Vector3(-15, 30, 50), 0.6, false, &"reach"],
	&"back": [&"Chest", Vector3(0.0, 0.08, 0.16), Vector3(-35, 180, 0), 0.66, false, &"reach"],
	&"hip": [&"Pelvis", Vector3(-0.2, -0.02, 0.08), Vector3(20, 40, 100), 0.55, true, &"walk"],
}

var guard_up := true
var weapon = CLAWS
var core: Node3D
var _grafts: Dictionary = {}
var _clocks: Dictionary = {}
var _materials: Array[StandardMaterial3D] = []
var _clip: StringName = &"locomotion"
## 0 lying in its pile by the fountain, 1 risen.
var risen := 1.0
var _rise_target := 1.0
var _second_stance := 0.0


func _ready() -> void:
	core = _husk(CORE_SCALE)
	core.name = "Core"
	add_child(core)
	for name: StringName in GRAFTS:
		var spec: Array = GRAFTS[name]
		var joint := (core.get("skeleton") as Node).get_node(String(spec[0])) as Node3D
		var graft := _husk(spec[3])
		graft.name = "Graft_%s" % name
		joint.add_child(graft)
		graft.position = spec[1]
		graft.rotation_degrees = spec[2]
		for part in graft.find_children("*", "MeshInstance3D", true, false):
			if (not spec[4] and part.name in [&"Thigh", &"Shin", &"Foot", &"Hips", &"Rags"]) or String(part.name).begins_with("Tatter"):
				(part as Node3D).visible = false
		_grafts[name] = graft
		_clocks[name] = randf()
		_flesh(joint, spec[1], spec[3])
	# Grey, soot-darkened dead flesh: the bodies read as one mass under the braziers.
	core.tint(Color(0.1, 0.095, 0.09), 0.55)
	# Every grafted body twitches and glances on its own, out of step with the rest.
	var seed_base := 0
	for name: StringName in _grafts:
		seed_base += 1
		_grafts[name].individualize(hash([String(name), seed_base]))
		_grafts[name].set("_traits", (_grafts[name].traits() as Dictionary).merged({"limp": 0.0}, true))


## The core's head watches the hero (set each step by the body controller).
var look_target: Vector3 = Vector3.INF:
	set(value):
		look_target = value
		if core != null:
			core.look_target = value


func _husk(size: float) -> Node3D:
	var rig := DUELIST.instantiate()
	rig.set("creature", 1)
	rig.set("body_style", 2)
	rig.set("weapon", CLAWS)
	rig.scale = Vector3.ONE * size
	return rig


## Swollen flesh where a body grows out of another, with an open wound.
func _flesh(joint: Node3D, at: Vector3, size: float) -> void:
	var material := Props.vertex_material(0.9)
	_materials.append(material)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 100.0) + 7
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	Props.blob(tool, at, 0.09 * size / 0.7, Vector3(1.2, 0.8, 1.0), SKIN, SKIN.darkened(0.35), rng)
	Props.blob(tool, at + Vector3(0.02, 0.03, -0.05) * size, 0.045 * size / 0.7, Vector3(1.4, 0.5, 0.6), WOUND, WOUND.darkened(0.4), rng)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Flesh"
	view.mesh = tool.commit()
	view.material_override = material
	joint.add_child(view)


## Called every physics step by the body controller.
func apply_motion(clip: StringName, phase: float, local_motion: Vector2, delta: float) -> void:
	if core == null:
		return
	_clip = clip
	risen = move_toward(risen, _rise_target, delta / 1.6)
	core.set("guard_up", guard_up)
	if clip == &"boss_phase" and phase > 0.5:
		_second_stance = 1.0
	if risen < 1.0 and clip != &"dead":
		# In the pile (a knocked-down body lying still), then rising out of it.
		core.apply_motion(&"knockdown", 0.5 if risen <= 0.0 else 0.72 + 0.28 * risen, Vector2.ZERO, delta)
	else:
		core.apply_motion(CORE_CLIPS.get(clip, clip), phase, local_motion, delta)
	var agitation := 1.0 + _second_stance * 0.8 + (0.6 if clip != &"locomotion" else 0.0)
	for name: StringName in _grafts:
		var graft: Node3D = _grafts[name]
		var rhythm: StringName = GRAFTS[name][5]
		var clock: float = _clocks[name]
		if clip == &"dead":
			graft.apply_motion(&"dead", phase, Vector2.ZERO, delta)
			continue
		if risen < 1.0:
			graft.apply_motion(&"dazed", 0.3 + 0.2 * risen, Vector2.ZERO, delta)
			continue
		match rhythm:
			&"reach":
				if clip in [&"grown_double_a", &"grown_double_b", &"grown_sweep", &"grown_spin"]:
					# It strikes with the main body, a beat behind.
					graft.apply_motion(&"melee_hook", clampf(phase - 0.06, 0.0, 1.0), Vector2.ZERO, delta)
				else:
					clock = fposmod(clock + delta * 0.45 * agitation, 1.0)
					graft.apply_motion(&"zombie_scratch", clock, Vector2.ZERO, delta)
			&"walk":
				clock = fposmod(clock + delta, 1.0)
				graft.apply_motion(&"locomotion", 0.0, Vector2(0, 0.6 * agitation), delta)
			_:
				clock = fposmod(clock + delta * 0.25 * agitation, 1.0)
				graft.apply_motion(&"dazed", 0.3 + 0.3 * clock, Vector2.ZERO, delta)
		_clocks[name] = clock


## World scale of the core body, whose legs carry the whole.
func gait_scale() -> float:
	return maxf(absf(core.global_basis.get_scale().z), 0.1) if core != null else 1.0


func track_velocity(velocity: Vector3, delta: float, busy: bool) -> void:
	if core != null:
		core.track_velocity(velocity, delta, busy)


func absorb(strength: float) -> void:
	if core != null:
		core.absorb(strength)


func set_weapon(_next) -> void:
	pass


## Lying in its pile until the fight starts; wake() raises it over about 1.6 s.
func lie_down() -> void:
	risen = 0.0
	_rise_target = 0.0


func wake() -> void:
	_rise_target = 1.0


## The main body's right claws.
func blade_segment() -> PackedVector3Array:
	if core == null or not core.is_inside_tree():
		return PackedVector3Array()
	return core.blade_segment()


func tint(color: Color, amount: float) -> void:
	if core != null:
		core.tint(color, amount)
	for material in _materials:
		material.albedo_color = Color.WHITE.lerp(color * 2.0, amount)
