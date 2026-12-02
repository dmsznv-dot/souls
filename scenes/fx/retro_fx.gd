extends CanvasLayer
## Autoload. Draws the retro post-process between the 3D frame and the HUD (HUD layers are 1+).
## F3 toggles the effect. flash() tints the frame for heavy impacts without strobing.

const SHADER := preload("res://scenes/fx/retro.gdshader")
const MAX_FLASHES_PER_SECOND := 3.0

var enabled: bool = true:
	set(value):
		enabled = value
		if _rect != null:
			_rect.visible = value

var _rect: ColorRect
var _material: ShaderMaterial
var _flash: float
var _last_flash_ms: int = -100000
var _veil: ColorRect


func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "RetroScreen"
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		enabled = not enabled


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta / maxf(Engine.time_scale, 0.05) * 5.0)
		_material.set_shader_parameter(&"flash", _flash)


## Fades the screen to a colour, runs midpoint (sync or async teleport / scene change / warmup)
## while fully covered, then fades back. Keeps the veil opaque until midpoint finishes so
## transitions never hitch mid-fade.
func pass_through(color: Color, midpoint: Callable, half: float = 0.45) -> void:
	_make_veil()
	_veil.color = Color(color, 0.0)
	var fade_in := create_tween()
	fade_in.tween_property(_veil, ^"color:a", 1.0, half).set_trans(Tween.TRANS_SINE)
	await fade_in.finished
	if midpoint.is_valid():
		await midpoint.call()
	await get_tree().create_timer(0.15).timeout
	if is_instance_valid(_veil):
		var fade_out := create_tween()
		fade_out.tween_property(_veil, ^"color:a", 0.0, half * 1.6).set_trans(Tween.TRANS_SINE)


## The screen held under an opaque veil at once (a continued run builds its place unseen).
func cover(color: Color) -> void:
	_make_veil()
	_veil.color = Color(color, 1.0)


## And lifted again.
func uncover(seconds: float = 1.2) -> void:
	if _veil == null:
		return
	var fade_out := create_tween()
	fade_out.tween_property(_veil, ^"color:a", 0.0, seconds).set_trans(Tween.TRANS_SINE)


func _make_veil() -> void:
	if _veil != null:
		return
	_veil = ColorRect.new()
	_veil.name = "Veil"
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)


## Brief full-screen tint. Rate-limited to stay under three flashes per second (WCAG 2.3.1).
func flash(strength: float, color: Color = Color(1.0, 0.55, 0.3)) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_flash_ms < 1000.0 / MAX_FLASHES_PER_SECOND:
		return
	_last_flash_ms = now
	_flash = clampf(strength, 0.0, 0.35)
	_material.set_shader_parameter(&"flash_color", color)
	_material.set_shader_parameter(&"flash", _flash)


func set_parameter(parameter: StringName, value: Variant) -> void:
	_material.set_shader_parameter(parameter, value)


## Puff of grey-violet dust cells at a world position (feet on a skid, landing, roll end).
## Uses a persistent particle pool so bursts never allocate or free nodes mid-frame.
func dust(at: Vector3, amount: int = 10, spread: float = 0.35) -> void:
	_mark(&"fx:dust")
	var particles := _next_dust()
	if particles == null:
		return
	particles.amount = maxi(amount, 1)
	if spread > 0.0:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		particles.emission_sphere_radius = spread
	else:
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	particles.global_position = at + Vector3.UP * 0.08
	particles.restart()
	particles.emitting = true


## Bright cells thrown from a blade's contact point. Shares one shader & mesh across all colors.
func sparks(at: Vector3, color: Color, count: int) -> void:
	_mark(&"fx:sparks")
	var particles := _next_spark()
	if particles == null:
		return
	particles.amount = maxi(count, 1)
	particles.color = color
	particles.global_position = at
	particles.restart()
	particles.emitting = true


## Flat ring that races outward from a slam or a nova, then fades.
func shockwave(at: Vector3, radius: float, color: Color = Color(1.0, 0.62, 0.3)) -> void:
	_mark(&"fx:shockwave")
	var slot := _next_ring()
	if slot.is_empty():
		return
	var ring: MeshInstance3D = slot["node"]
	var mat: StandardMaterial3D = slot["mat"]
	var prev_tween: Tween = slot["tween"]
	if prev_tween != null and prev_tween.is_valid():
		prev_tween.kill()
	mat.albedo_color = Color(color.r, color.g, color.b, 1.0)
	ring.visible = true
	ring.global_position = Vector3(at.x, at.y + 0.1, at.z)
	ring.scale = Vector3(0.2, 0.25, 0.2)
	var tween := ring.create_tween()
	tween.tween_property(ring, ^"scale", Vector3(radius, 0.25, radius), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(mat, ^"albedo_color:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: ring.visible = false)
	slot["tween"] = tween
	dust(at, 18, radius * 0.5)


## Draws each effect once, just in front of the camera, while a level loads: the renderer
## builds their shader and pipeline state then, not during the first jump or hit.
func prewarm(camera: Camera3D) -> void:
	_ensure_pools()
	if camera == null:
		return
	var at := camera.global_position - camera.global_basis.z * 2.5 + Vector3.DOWN * 0.6
	dust(at, 1)
	sparks(at, Color(1.0, 0.64, 0.42), 1)
	shockwave(at, 0.3)


## Lightweight visual copies of all RetroFX shaders for ShaderWarmup (off-screen layer).
func warmup_samples() -> Node3D:
	var holder := Node3D.new()
	holder.name = "RetroFXSamples"
	var d := _make_dust_emitter()
	d.amount = 2
	d.one_shot = false
	# Started once the caller has put the holder in the tree (a restart reads the transform).
	d.set_deferred(&"emitting", true)
	holder.add_child(d)
	var s := _make_spark_emitter()
	s.amount = 2
	s.one_shot = false
	s.set_deferred(&"emitting", true)
	holder.add_child(s)
	var r := MeshInstance3D.new()
	r.mesh = _ring_mesh()
	r.material_override = _make_ring_material(Color(1.0, 0.62, 0.3))
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(r)
	return holder


var _pool_root: Node3D
var _dust_pool: Array[CPUParticles3D] = []
var _dust_cursor := 0
var _spark_pool: Array[CPUParticles3D] = []
var _spark_cursor := 0
var _ring_pool: Array[Dictionary] = []
var _ring_cursor := 0
var _dust_mesh_cache: BoxMesh
var _spark_mesh_cache: BoxMesh
var _ring_mesh_cache: TorusMesh


func _ensure_pools() -> void:
	if _pool_root != null and is_instance_valid(_pool_root):
		return
	_pool_root = Node3D.new()
	_pool_root.name = "FxPool"
	add_child(_pool_root)
	_dust_pool.clear()
	_spark_pool.clear()
	_ring_pool.clear()
	for i in 8:
		var d := _make_dust_emitter()
		d.name = "Dust%d" % i
		_pool_root.add_child(d)
		_dust_pool.append(d)
		var s := _make_spark_emitter()
		s.name = "Spark%d" % i
		_pool_root.add_child(s)
		_spark_pool.append(s)
	for i in 4:
		var ring := MeshInstance3D.new()
		ring.name = "Ring%d" % i
		ring.mesh = _ring_mesh()
		var mat := _make_ring_material(Color(1.0, 0.62, 0.3))
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		ring.visible = false
		_pool_root.add_child(ring)
		_ring_pool.append({"node": ring, "mat": mat, "tween": null})


func _next_dust() -> CPUParticles3D:
	if get_tree().current_scene == null:
		return null
	_ensure_pools()
	var node := _dust_pool[_dust_cursor]
	_dust_cursor = (_dust_cursor + 1) % _dust_pool.size()
	return node


func _next_spark() -> CPUParticles3D:
	if get_tree().current_scene == null:
		return null
	_ensure_pools()
	var node := _spark_pool[_spark_cursor]
	_spark_cursor = (_spark_cursor + 1) % _spark_pool.size()
	return node


func _next_ring() -> Dictionary:
	if get_tree().current_scene == null:
		return {}
	_ensure_pools()
	var slot := _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % _ring_pool.size()
	return slot


func _make_dust_emitter() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.mesh = _dust_mesh()
	particles.amount = 10
	particles.lifetime = 0.55
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.local_coords = false
	particles.direction = Vector3.UP
	particles.spread = 75.0
	particles.gravity = Vector3(0, -1.5, 0)
	particles.initial_velocity_min = 0.4
	particles.initial_velocity_max = 1.4
	particles.damping_min = 2.0
	particles.damping_max = 3.0
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.3
	particles.emitting = false
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return particles


func _make_spark_emitter() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.mesh = _spark_mesh()
	particles.amount = 12
	particles.lifetime = 0.31
	particles.one_shot = true
	particles.explosiveness = 0.98
	particles.local_coords = false
	particles.spread = 130.0
	particles.direction = Vector3.UP
	particles.gravity = Vector3(0.0, -8.0, 0.0)
	particles.initial_velocity_min = 2.3
	particles.initial_velocity_max = 4.8
	particles.emitting = false
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return particles


func _dust_mesh() -> BoxMesh:
	if _dust_mesh_cache == null:
		_dust_mesh_cache = BoxMesh.new()
		_dust_mesh_cache.size = Vector3(0.07, 0.07, 0.07)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.5, 0.58, 0.8)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_mesh_cache.material = mat
	return _dust_mesh_cache


func _spark_mesh() -> BoxMesh:
	if _spark_mesh_cache == null:
		_spark_mesh_cache = BoxMesh.new()
		_spark_mesh_cache.size = Vector3(0.045, 0.072, 0.045)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.vertex_color_use_as_albedo = true
		glow.albedo_color = Color.WHITE
		_spark_mesh_cache.material = glow
	return _spark_mesh_cache


func _ring_mesh() -> TorusMesh:
	if _ring_mesh_cache == null:
		_ring_mesh_cache = TorusMesh.new()
		_ring_mesh_cache.inner_radius = 0.82
		_ring_mesh_cache.outer_radius = 1.0
		_ring_mesh_cache.rings = 24
		_ring_mesh_cache.ring_segments = 4
	return _ring_mesh_cache


func _make_ring_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


func _mark(label: StringName) -> void:
	var perf := get_node_or_null(^"/root/Perf")
	if perf != null:
		perf.mark(label)
