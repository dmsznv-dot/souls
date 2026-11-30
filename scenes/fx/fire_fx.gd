extends Node3D
## A living fire like the bonfire's, at any size and in two colours: soft textured tongues that
## rise, lean with the wind and fade; a hot core at the root; sparks drifting up and out; a thin
## wisp of smoke; and a light that breathes (scenes/fx/fire_light.gd, which also leans the
## flames in gusts). Torches, braziers, hearths and the barrows' grave fires use it.
##
## The barrows' fires are violet and start unlit: kindle() brings them up over about a second
## (a puff of sparks, the light swelling), snuff() puts them out.

const FireLight = preload("res://scenes/fx/fire_light.gd")

## 1: a torch's flame, about half a metre tall. A brazier is about 1.6, a hearth 1.3.
var size := 1.0
## &"orange", &"violet" or &"blood".
var palette: StringName = &"orange"
var light_energy := 1.4
var light_range := 6.0
## Profile for the light's flicker: &"torch" (open flame), &"lantern", &"bonfire".
var profile: StringName = &"torch"
var lit := true

var light: OmniLight3D
var _flicker: Node
var _parts: Array[CPUParticles3D] = []
var _level := 1.0
var _target := 1.0

static var _textures := {}
static var _materials := {}
static var _ramps := {}
static var _curves := {}

const PALETTES := {
	&"orange": [Color(1.0, 0.92, 0.6), Color(1.0, 0.55, 0.16), Color(0.55, 0.12, 0.04), Color(1.0, 0.54, 0.18)],
	&"violet": [Color(0.96, 0.86, 1.0), Color(0.72, 0.30, 1.0), Color(0.24, 0.05, 0.48), Color(0.76, 0.32, 1.0)],
	# The Summit's bowls: a deep red fire with a pale core.
	&"blood": [Color(1.0, 0.72, 0.55), Color(0.92, 0.1, 0.05), Color(0.3, 0.01, 0.01), Color(1.0, 0.12, 0.07)],
}


func _ready() -> void:
	var colors: Array = PALETTES.get(palette, PALETTES[&"orange"])
	var tongues := _particles("Flames", &"tongue", maxi(8, int(14 * size)), 0.62, 0.32 * size, true)
	tongues.emission_sphere_radius = 0.06 * size
	tongues.initial_velocity_min = 0.35 * size
	tongues.initial_velocity_max = 0.8 * size
	tongues.gravity = Vector3(0, 1.4 * size, 0)
	tongues.color_ramp = _cached_ramp("%s_tongues" % palette, [[0.0, Color(colors[0], 0.0)], [0.12, Color(colors[0], 0.95)], [0.45, Color(colors[1], 0.8)], [1.0, Color(colors[2], 0.0)]])
	tongues.scale_amount_curve = _cached_curve("tongues", [[0.0, 0.55], [0.3, 1.0], [1.0, 0.35]])
	var core := _particles("CoreFlames", &"glow", 4, 0.32, 0.42 * size, true)
	core.emission_sphere_radius = 0.03 * size
	core.initial_velocity_min = 0.05
	core.initial_velocity_max = 0.2 * size
	core.color_ramp = _cached_ramp("%s_core" % palette, [[0.0, Color(colors[0], 0.0)], [0.25, Color(colors[0], 0.7)], [1.0, Color(colors[1], 0.0)]])
	var sparks := _particles("Sparks", &"spark", maxi(3, int(5 * size)), 1.6, 0.045 * maxf(size, 0.7), true)
	sparks.emission_sphere_radius = 0.1 * size
	sparks.spread = 40.0
	sparks.initial_velocity_min = 0.4 * size
	sparks.initial_velocity_max = 1.1 * size
	sparks.gravity = Vector3(0, 0.5, 0)
	sparks.damping_min = 0.3
	sparks.damping_max = 0.8
	sparks.color_ramp = _cached_ramp("%s_sparks" % palette, [[0.0, Color(colors[0], 1.0)], [0.6, Color(colors[1], 0.9)], [1.0, Color(colors[2], 0.0)]])
	var smoke := _particles("Smoke", &"puff", maxi(2, int(3 * size)), 2.2, 0.34 * size, false)
	smoke.position = Vector3(0, 0.3 * size, 0)
	smoke.emission_sphere_radius = 0.05 * size
	smoke.initial_velocity_min = 0.25 * size
	smoke.initial_velocity_max = 0.45 * size
	smoke.gravity = Vector3(0, 0.25, 0)
	var haze := Color(0.08, 0.07, 0.07) if palette == &"orange" else Color(0.14, 0.06, 0.22)
	smoke.color_ramp = _cached_ramp("%s_smoke" % palette, [[0.0, Color(haze, 0.0)], [0.25, Color(haze, 0.28)], [1.0, Color(haze, 0.0)]])
	smoke.scale_amount_curve = _cached_curve("smoke", [[0.0, 0.5], [1.0, 1.6]])
	light = OmniLight3D.new()
	light.name = "WatchFire" if palette == &"orange" else "GraveFire"
	light.light_color = colors[3]
	light.light_energy = light_energy
	light.omni_range = light_range
	light.omni_attenuation = 0.85 if palette == &"violet" else 0.95
	light.position = Vector3(0, (0.20 if palette == &"violet" else 0.32) * size, 0)
	add_child(light)
	if light_energy <= 0.0:
		# A fire that only shows (many fires near each other share the lights of a few).
		_want_light(false)
		light.light_energy = 0.0
	_flicker = FireLight.new()
	_flicker.name = "Flicker"
	_flicker.profile = profile
	light.add_child(_flicker)
	_level = 1.0 if lit else 0.0
	_target = _level
	_apply()


## Lights the fire: it catches over about a second with a puff of sparks.
func kindle() -> void:
	if _target >= 1.0:
		return
	_target = 1.0
	for part in _parts:
		if part.name == &"Sparks":
			part.restart()


func snuff() -> void:
	_target = 0.0


func is_lit() -> bool:
	return _target > 0.5


func _process(delta: float) -> void:
	if is_equal_approx(_level, _target):
		return
	_level = move_toward(_level, _target, delta / (1.1 if _target > _level else 0.6))
	_apply()


func _apply() -> void:
	for part in _parts:
		part.emitting = _level > 0.05
	if _flicker != null:
		_flicker.ignition = _level
	_want_light(_level > 0.01 and light_energy > 0.0)
	if _level < 1.0 and _flicker == null:
		light.light_energy = light_energy * _level


func _particles(label: String, tex_kind: StringName, amount: int, lifetime: float, quad: float, additive: bool) -> CPUParticles3D:
	var part := CPUParticles3D.new()
	part.name = label
	part.amount = amount
	part.lifetime = lifetime
	part.randomness = 0.4
	part.lifetime_randomness = 0.3
	part.local_coords = false
	var mesh := QuadMesh.new()
	mesh.size = Vector2(quad, quad * (1.5 if label == "Flames" else 1.0))
	mesh.material = _shared_material(tex_kind, additive)
	part.mesh = mesh
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	part.direction = Vector3.UP
	part.spread = 14.0
	part.angle_min = -18.0
	part.angle_max = 18.0
	part.scale_amount_min = 0.7
	part.scale_amount_max = 1.3
	add_child(part)
	_parts.append(part)
	return part


static func _shared_material(tex_kind: StringName, additive: bool) -> StandardMaterial3D:
	var key := "%s_%s" % [tex_kind, "add" if additive else "mix"]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
		material.albedo_texture = _texture(tex_kind)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_materials[key] = material
	return _materials[key]


static func _cached_ramp(key: String, points: Array) -> Gradient:
	if not _ramps.has(key):
		_ramps[key] = _ramp(points)
	return _ramps[key]


static func _cached_curve(key: String, points: Array) -> Curve:
	if not _curves.has(key):
		_curves[key] = _curve(points)
	return _curves[key]


static func _ramp(points: Array) -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array()
	ramp.colors = PackedColorArray()
	for p: Array in points:
		ramp.add_point(p[0], p[1])
	return ramp


static func _curve(points: Array) -> Curve:
	var curve := Curve.new()
	for p: Array in points:
		curve.add_point(Vector2(p[0], p[1]))
	return curve


## Small pixel textures, made once: a flame tongue (a teardrop, ragged at the top), a soft glow,
## a spark, a smoke puff.
static func _texture(kind: StringName) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var w := 16
	var h := 24 if kind == &"tongue" else 16
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for y in h:
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var v := (y + 0.5) / h
			var a := 0.0
			match kind:
				&"tongue":
					# Wide and round at the bottom (v = 1), narrowing to a tip at the top.
					var width := sin(clampf(v, 0.0, 1.0) * PI * 0.62 + 0.25) * pow(v, 0.55)
					a = clampf(1.0 - absf(u) / maxf(width, 0.01), 0.0, 1.0)
					a = pow(a, 0.7) * smoothstep(0.0, 0.25, v) * (0.85 + 0.15 * rng.randf())
				&"glow":
					a = pow(clampf(1.0 - Vector2(u, v * 2.0 - 1.0).length(), 0.0, 1.0), 1.4)
				&"spark":
					a = 1.0 if Vector2(u, v * 2.0 - 1.0).length() < 0.45 else 0.0
				_:
					var r := Vector2(u, v * 2.0 - 1.0).length() + rng.randf_range(-0.12, 0.12)
					a = clampf(1.0 - r, 0.0, 1.0) * 0.9
			image.set_pixel(x, y, Color(1, 1, 1, a))
	var texture := ImageTexture.create_from_image(image)
	_textures[kind] = texture
	return texture


## Whether this fire wants its light on; LightBudget keeps the nearest lights within the
## renderer's limit (a light it has switched off stays off until it is near again).
func _want_light(on: bool) -> void:
	var budget := get_node_or_null(^"/root/LightBudget")
	if budget != null:
		budget.set_wanted(light, on)
	else:
		light.visible = on
