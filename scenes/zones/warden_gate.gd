extends Node3D
## The great ring over the warden's steps at the Flooded Crossing: a standing arch of rough
## stones round a disc 4.8 m across that burns open from its centre onto the eclipse's violet
## vortex (the same shader as the ruins' ring), embers wheeling round its rim, a strong light
## thrown over the water. Shut until open(); then standing before it and pressing interact
## sends the hero through (entered).
##
## Local space: the disc faces +Z, its centre RISE above the node; the hero stands at THRESHOLD.

signal entered

const PORTAL_SHADER := preload("res://scenes/expedition/gate/eclipse_portal.gdshader")
const ScreenPrompt = preload("res://scenes/ui/screen_prompt.gd")
const RADIUS := 2.4
const RISE := 3.0
const THRESHOLD := Vector3(0.0, 0.0, 1.9)
const REACH := 2.2
const STONES := 18

var player: Node3D
var is_open := false
var locked := false
var amount: float:
	set(value):
		amount = value
		_material.set_shader_parameter(&"open_amount", value)

var _material := ShaderMaterial.new()
var _light: OmniLight3D
var _rim: CPUParticles3D
var _motes: CPUParticles3D
var _prompt: Label3D
var _clock := 0.0


func _ready() -> void:
	_material.shader = PORTAL_SHADER
	var disc := MeshInstance3D.new()
	disc.name = "Vortex"
	var quad := QuadMesh.new()
	quad.size = Vector2(RADIUS * 2.0, RADIUS * 2.0)
	disc.mesh = quad
	disc.material_override = _material
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	disc.position = Vector3(0, RISE, 0)
	_arch()
	_light = OmniLight3D.new()
	_light.name = "GateLight"
	_light.light_color = Color(0.7, 0.42, 1.0)
	_light.light_energy = 0.0
	_light.omni_range = 18.0
	_light.omni_attenuation = 0.8
	add_child(_light)
	_light.position = Vector3(0, RISE, 1.4)
	_rim = _particles("Rim", 90, 1.6, RADIUS, Vector2(0.06, 0.06))
	_motes = _particles("Motes", 40, 3.2, RADIUS * 0.6, Vector2(0.04, 0.04))
	_motes.direction = Vector3(0, 0, 1)
	_motes.spread = 30.0
	_motes.initial_velocity_min = 0.4
	_motes.initial_velocity_max = 1.1
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.text = "E / A   Step through"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.modulate = Color(0.85, 0.78, 1.0)
	_prompt.visible = false
	add_child(_prompt)
	ScreenPrompt.adopt(_prompt, 22)
	_prompt.position = THRESHOLD + Vector3(0, 1.9, 0)
	amount = 0.0


## Rough stones in a ring round the disc, two footing blocks under it.
func _arch() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.3, 0.29, 0.31)
	stone.roughness = 0.95
	for i in STONES:
		var angle := TAU * i / STONES
		var block := MeshInstance3D.new()
		var box := BoxMesh.new()
		var big := 0.55 + 0.15 * float((i * 7) % 3) / 2.0
		box.size = Vector3(big, 0.7 + 0.1 * float(i % 2), 0.6)
		block.mesh = box
		block.material_override = stone
		add_child(block)
		block.position = Vector3(cos(angle), sin(angle), 0) * (RADIUS + 0.35) + Vector3(0, RISE, 0)
		block.rotation.z = angle + PI * 0.5
	for side: float in [-1.0, 1.0]:
		var foot := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.9, 0.9)
		foot.mesh = box
		foot.material_override = stone
		add_child(foot)
		foot.position = Vector3(side * 1.7, 0.45, 0)


func _particles(node_name: String, count: int, life: float, radius: float, size: Vector2) -> CPUParticles3D:
	var embers := CPUParticles3D.new()
	embers.name = node_name
	embers.emitting = false
	embers.amount = count
	embers.lifetime = life
	var quad := QuadMesh.new()
	quad.size = size
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = glow
	embers.mesh = quad
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	embers.emission_ring_axis = Vector3(0, 0, 1)
	embers.emission_ring_radius = radius
	embers.emission_ring_inner_radius = radius * 0.9
	embers.emission_ring_height = 0.1
	embers.gravity = Vector3(0, 0.25, 0)
	embers.orbit_velocity_min = 0.12
	embers.orbit_velocity_max = 0.25
	embers.initial_velocity_min = 0.05
	embers.initial_velocity_max = 0.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.72, 0.4, 1.0))
	ramp.set_color(1, Color(0.6, 0.4, 1.0, 0.0))
	embers.color_ramp = ramp
	add_child(embers)
	embers.position = Vector3(0, RISE, 0.1)
	return embers


func open(duration: float = 3.5) -> void:
	if is_open:
		return
	is_open = true
	_rim.emitting = true
	_motes.emitting = true
	var tween := create_tween()
	tween.tween_property(self, ^"amount", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(_light, ^"light_energy", 11.0, duration)


func can_enter() -> bool:
	if locked or not is_open or amount < 0.6 or not is_instance_valid(player):
		return false
	var combat := player.get_node_or_null(^"Combat")
	if combat != null and (combat.health <= 0.0 or combat.action == &"dead"):
		return false
	return to_local(player.global_position).distance_to(THRESHOLD) < REACH


func _process(delta: float) -> void:
	_clock += delta
	_prompt.visible = can_enter()
	if is_open and amount >= 1.0:
		# The open ring breathes.
		_light.light_energy = 11.0 + 2.0 * sin(_clock * 1.7)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and can_enter():
		get_viewport().set_input_as_handled()
		locked = true
		entered.emit()
