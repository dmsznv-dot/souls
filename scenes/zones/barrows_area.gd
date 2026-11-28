extends "res://scenes/zones/zone_area.gd"
## The Barrow Downs, west of the bonfire. Out of the trees the ground opens under a cold wind:
## low barrows, leaning headstones, a few dead trees, mist in the hollow, and on the far rise a
## great stone circle. A chain-link fence closes the downs off from the forest; a wide tear in
## it lets the player in, and a second, latched gate further along opens once the circle's
## stone is turned, a short way back to the bonfire.
##
## Two ways to the circle: the ridge on the left (open, a few rocks for cover, a long view, few
## graves) and the hollow on the right (barrows, three grave groups, closed sightlines). Two
## cross paths link them, so an ambush never leaves only a queue of narrow fights.
##
## Local space: the entry at the forest's edge (y 0, level with the clearing), the downs run
## toward -Z (west in the forest), x across (about +-46 m), the circle near z -98.

const Emergence = preload("res://scenes/zones/emergence.gd")
const GRAVESTONE = preload("res://assets/environment/graveyard-kit/gravestone-decorative.glb")
const URN = preload("res://assets/environment/graveyard-kit/urn-round.glb")

const HALF_WIDTH := 46.0
const DEPTH := 121.0
const RIDGE_X := -22.0
const HOLLOW_X := 16.0
const CIRCLE := Vector2(0.0, -98.0)
const CIRCLE_Y := 3.0
const CIRCLE_RADIUS := 9.5
const FENCE_Z := -9.0
## The tear the player walks through, and the latched gate for the way back.
const TEAR := Vector2(-3.5, 3.5)
const GATE := Vector2(19.5, 23.5)
const MOUNDS := [Vector4(25.0, -45.0, 5.0, 2.2), Vector4(26.0, -67.0, 4.5, 2.0), Vector4(4.0, -30.0, 4.0, 1.7),
		Vector4(32.0, -24.0, 3.5, 1.5), Vector4(-36.0, -62.0, 4.0, 1.6)]
## Grave groups: id -> [centre (x, z), radius it wakes within, graves, foe kinds].
const GROUPS := {
	&"hollow_a": [Vector2(13.0, -30.0), 11.0, 5, [&"husk", &"husk", &"ghoul", &"husk", &"husk"]],
	&"hollow_b": [Vector2(11.0, -52.0), 11.0, 5, [&"husk", &"shieldbearer", &"husk", &"husk", &"husk"]],
	&"hollow_c": [Vector2(17.0, -74.0), 11.0, 5, [&"husk", &"husk", &"husk", &"spearman", &"husk"]],
	&"ridge": [Vector2(-28.0, -50.0), 10.0, 4, [&"husk", &"spearman", &"husk", &"husk"]],
	&"circle": [Vector2(0.0, -98.0), 14.0, 3, [&"husk", &"husk", &"husk"]],
}

signal story(text: String)

var emergence: Emergence
var _noise := FastNoiseLite.new()
var _stone: Node3D
var _gate_body: CollisionShape3D
var _gate_panel: Node3D
var _prompt: Label3D
var _turning := false


func _init() -> void:
	zone_id = "barrows"
	weather_preset = &"barrows"
	title = "THE BARROW DOWNS"
	bounds = AABB(Vector3(-HALF_WIDTH - 1.0, -12.0, -DEPTH - 2.0), Vector3(HALF_WIDTH * 2.0 + 2.0, 40.0, DEPTH + 4.0))
	entry_local = Vector3(0, 0, -2.0)
	respawn_local = Vector3(0, 0, -2.0)
	# Close enough to be built while the player walks the side way, not while at the bonfire.
	load_distance = Vector2(48.0, 85.0)
	_noise.seed = 31
	_noise.frequency = 0.035


# ---------------------------------------------------------------- terrain

func height(x: float, z: float) -> float:
	var h := 1.1 * _noise.get_noise_2d(x, z)
	# The ridge: rising from the entrance yard to an 8 m crest, falling again to the circle.
	var ridge_top := 0.0
	if z < -8.0:
		ridge_top = 8.0 * smoothstep(-8.0, -40.0, z) * (1.0 - smoothstep(-80.0, -96.0, z)) + CIRCLE_Y * smoothstep(-80.0, -96.0, z)
	h += ridge_top * (1.0 - smoothstep(3.0, 20.0, absf(x - ridge_x(z))))
	# The hollow: 2.5 m down between the barrows.
	var hollow := smoothstep(-8.0, -22.0, z) * (1.0 - smoothstep(-80.0, -92.0, z))
	h -= 2.5 * hollow * (1.0 - smoothstep(4.0, 14.0, absf(x - hollow_x(z))))
	for mound: Vector4 in MOUNDS:
		var d := Vector2(x - mound.x, z - mound.y).length()
		if d < mound.z:
			h += mound.w * (0.5 + 0.5 * cos(PI * d / mound.z))
	# The circle stands on a level rise.
	var to_circle := Vector2(x, z).distance_to(CIRCLE)
	h = lerpf(h, CIRCLE_Y, 1.0 - smoothstep(CIRCLE_RADIUS + 2.5, CIRCLE_RADIUS + 7.0, to_circle))
	# Steep banks close the downs at the sides and the far end.
	var edge := minf(HALF_WIDTH - absf(x), DEPTH + z)
	h += 7.0 * (1.0 - smoothstep(0.0, 8.0, edge))
	# The entrance yard, level with the side way out of the forest.
	return lerpf(h, 0.0, 1.0 - smoothstep(-5.0, -13.0, z))


func ridge_x(z: float) -> float:
	return RIDGE_X + 5.0 * sin(z * 0.045)


func hollow_x(z: float) -> float:
	return HOLLOW_X + 5.0 * sin(z * 0.06 + 1.0)


func point(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


func _ground_color(x: float, z: float, y: float) -> Color:
	var grass := Color(0.15, 0.17, 0.13).lerp(Color(0.2, 0.2, 0.15), _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5)
	# The hollow is wetter and darker; the crest paler and wind-scoured.
	grass = grass.lerp(Color(0.1, 0.11, 0.09), clampf(-y / 2.5, 0.0, 1.0) * 0.7)
	grass = grass.lerp(Color(0.23, 0.22, 0.18), clampf((y - 4.0) / 4.0, 0.0, 1.0) * 0.5)
	var path := 0.0
	if z < -8.0:
		path = maxf(path, 1.0 - smoothstep(1.2, 2.4, absf(x - ridge_x(z))))
		path = maxf(path, 1.0 - smoothstep(1.4, 2.6, absf(x - hollow_x(z))))
	path = maxf(path, 1.0 - smoothstep(CIRCLE_RADIUS - 1.0, CIRCLE_RADIUS + 1.5, Vector2(x, z).distance_to(CIRCLE)))
	path = maxf(path, 1.0 - smoothstep(4.0, 9.0, -z))
	return grass.lerp(Color(0.24, 0.2, 0.15), path * 0.75)


func _terrain() -> void:
	var width := int(HALF_WIDTH * 2.0) + 1
	var depth := int(DEPTH)
	var heights := PackedFloat32Array()
	heights.resize(width * depth)
	for j in depth:
		var z := -1.0 - (depth - 1 - j)
		for i in width:
			heights[j * width + i] = height(-HALF_WIDTH + i, z)
	# Collision: one height map, a metre a sample, centred on the downs.
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = heights
	var holder := CollisionShape3D.new()
	holder.shape = shape
	_geometry.add_child(holder)
	holder.position = Vector3(0, 0, -1.0 - (depth - 1) * 0.5)
	# Visual: chunks of 30 m, so no mesh spans more lights than the renderer gives one object.
	var chunk := 30
	var ground := Props.vertex_material(0.95)
	for ci in range(0, width - 1, chunk):
		for cj in range(0, depth - 1, chunk):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_smooth_group(-1)
			for i in range(ci, mini(ci + chunk, width - 1)):
				for j in range(cj, mini(cj + chunk, depth - 1)):
					var x0 := -HALF_WIDTH + i
					var z0 := -1.0 - (depth - 1 - j)
					var p00 := Vector3(x0, heights[j * width + i], z0)
					var p10 := Vector3(x0 + 1, heights[j * width + i + 1], z0)
					var p01 := Vector3(x0, heights[(j + 1) * width + i], z0 + 1)
					var p11 := Vector3(x0 + 1, heights[(j + 1) * width + i + 1], z0 + 1)
					var c := _ground_color(x0 + 0.5, z0 + 0.5, (p00.y + p11.y) * 0.5)
					tool.set_color(c)
					# Front faces up: (p00, p10, p11) and (p00, p11, p01) wind clockwise from above.
					for v in [p00, p10, p11, p00, p11, p01]:
						tool.add_vertex(v)
			tool.generate_normals()
			var view := MeshInstance3D.new()
			view.name = "Ground_%d_%d" % [ci, cj]
			view.mesh = tool.commit()
			view.material_override = ground
			_visual.add_child(view)


# ---------------------------------------------------------------- layout

func _warmup_samples(holder: Node3D) -> void:
	var fence := MeshInstance3D.new()
	fence.mesh = QuadMesh.new()
	fence.material_override = _fence_material()
	holder.add_child(fence)
	var stone_view := GRAVESTONE.instantiate() as Node3D
	holder.add_child(stone_view)
	_weather_stone(stone_view)
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.material_override = Props.vertex_material(0.95)
	holder.add_child(ground)
	holder.add_child(Detail.mist(Vector3.ZERO, Vector3.ONE, 2))


func _layout() -> void:
	_terrain()
	await pace()
	# Banks the player cannot climb: invisible walls just inside the steep edges.
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * (HALF_WIDTH - 1.0), 4.0, -DEPTH * 0.5), Vector3(1.0, 20.0, DEPTH + 2.0), null)
	box(Vector3(0, 4.0, -DEPTH + 1.0), Vector3(HALF_WIDTH * 2.0, 20.0, 1.0), null)
	# The yard's sides: the forest's thicket continues to the fence.
	for side: float in [-1.0, 1.0]:
		box(Vector3(side * 8.0, 2.0, -0.5), Vector3(11.0, 6.0, 1.0), null)
	await pace()
	_fence()
	await pace()
	_circle()
	await pace()
	_graves()
	await pace()
	_ridge_cover()
	await pace()
	_trees()
	await pace()
	lamp(Vector3(TEAR.y + 0.8, 2.3, FENCE_Z + 0.6), 6.0, 8.0, Color(1.0, 0.6, 0.28), &"lantern", "Lamp")
	lamp(Vector3(GATE.x - 0.8, 2.2, FENCE_Z + 0.6), 4.0, 6.0, Color(1.0, 0.56, 0.24), &"torch", "WatchFireGate")
	cold_light(point(CIRCLE.x, CIRCLE.y) + Vector3(0, 2.4, 0), 2.0, 12.0, Color(0.55, 0.45, 1.0))
	loop_sound("res://assets/audio/ambience/rain.ogg", Vector3(0, 3.0, -50.0), -12.0, 20.0)


func _detail_nodes() -> void:
	ambient(Detail.mist(Vector3(hollow_x(-50.0), -1.2, -50.0), Vector3(10.0, 0.4, 30.0), 18))
	ambient(Detail.mist(point(CIRCLE.x, CIRCLE.y) + Vector3(0, 0.5, 0), Vector3(9.0, 0.3, 9.0), 8))
	_prompt = Label3D.new()
	_prompt.name = "StonePrompt"
	_prompt.text = "E / A   Turn the marked stone"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.modulate = Color(0.86, 0.8, 1.0)
	_prompt.visible = false
	_content.add_child(_prompt)
	_prompt.position = point(CIRCLE.x, CIRCLE.y) + Vector3(0, 2.2, 0)
	preload("res://scenes/ui/screen_prompt.gd").adopt(_prompt, 22)


## Chain-link on iron posts across the downs' mouth: a wide tear to walk through, a latched
## gate further along (open once the circle's stone is turned), torn and sagging panels.
func _fence() -> void:
	var mesh := _fence_material()
	var post_color := Color(0.17, 0.17, 0.18)
	var d: Detail = Detail.new(611)
	var x := -HALF_WIDTH + 1.5
	while x < HALF_WIDTH - 1.5:
		var next := x + 4.5
		var mid := (x + next) * 0.5
		var base := point(x, FENCE_Z)
		d.frustum(d.opaque, base - Vector3(0, 0.2, 0), 0.06, 0.05, 2.6, 5, post_color, post_color.lightened(0.1))
		var in_tear := mid > TEAR.x - 2.0 and mid < TEAR.y + 2.0
		var in_gate := mid > GATE.x and mid < GATE.y
		if not in_tear and not in_gate:
			var torn := absf(mid - (TEAR.x - 4.0)) < 2.5 or absf(mid - (TEAR.y + 4.0)) < 2.5
			_panel(mesh, point(x, FENCE_Z), point(next, FENCE_Z), 2.2 if not torn else 1.3, torn)
			box(Vector3(mid, point(mid, FENCE_Z).y + 1.1, FENCE_Z), Vector3(4.5, 2.4, 0.15), null)
		x = next
	# The latched gate: a panel on its own pivot, solid until opened.
	_gate_panel = Node3D.new()
	_gate_panel.name = "LatchedGate"
	_content.add_child(_gate_panel)
	_gate_panel.position = point(GATE.x, FENCE_Z)
	var view := _panel(mesh, Vector3.ZERO, Vector3(GATE.y - GATE.x, 0, 0), 2.1, false)
	view.reparent(_gate_panel, false)
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(GATE.y - GATE.x, 2.4, 0.2)
	holder.shape = shape
	_geometry.add_child(holder)
	holder.position = point((GATE.x + GATE.y) * 0.5, FENCE_Z) + Vector3(0, 1.2, 0)
	_gate_body = holder
	d.attach(_visual, "FencePosts")
	_apply_progress()


func _fence_material() -> StandardMaterial3D:
	# A diamond wire mesh drawn into a small texture: large diamonds, so the retro filter's
	# coarse grid does not turn them into shimmer.
	var size := 32
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for py in size:
		for px in size:
			var a := (px + py) % size
			var b := (px - py + size) % size
			var wire := a < 2 or b < 2
			image.set_pixel(px, py, Color(0.55, 0.56, 0.58, 1.0) if wire else Color(0, 0, 0, 0))
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.metallic = 0.5
	material.roughness = 0.6
	return material


func _panel(material: Material, a: Vector3, b: Vector3, tall: float, torn: bool) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := (b - a).length()
	var cells := 8
	for k in cells:
		var t0 := float(k) / cells
		var t1 := float(k + 1) / cells
		# The wire sags between posts, and a torn panel hangs lower in the middle.
		var sag0 := 0.12 * sin(PI * t0) + (0.6 * sin(PI * t0) if torn else 0.0)
		var sag1 := 0.12 * sin(PI * t1) + (0.6 * sin(PI * t1) if torn else 0.0)
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		var top0 := p0 + Vector3(0, tall - sag0, 0)
		var top1 := p1 + Vector3(0, tall - sag1, 0)
		var u0 := t0 * span / 0.5
		var u1 := t1 * span / 0.5
		var v_top := tall / 0.5
		tool.set_uv(Vector2(u0, v_top)); tool.add_vertex(p0 + Vector3(0, 0.05, 0))
		tool.set_uv(Vector2(u1, v_top)); tool.add_vertex(p1 + Vector3(0, 0.05, 0))
		tool.set_uv(Vector2(u1, 0)); tool.add_vertex(top1)
		tool.set_uv(Vector2(u0, v_top)); tool.add_vertex(p0 + Vector3(0, 0.05, 0))
		tool.set_uv(Vector2(u1, 0)); tool.add_vertex(top1)
		tool.set_uv(Vector2(u0, 0)); tool.add_vertex(top0)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(view)
	return view


## The stone circle on its rise: twelve standing stones with gaps between them, and at the
## centre the marked stone the player turns.
func _circle() -> void:
	var d: Detail = Detail.new(612)
	var center := point(CIRCLE.x, CIRCLE.y)
	var stone_color := Color(0.27, 0.27, 0.27)
	for k in 12:
		var angle := TAU * k / 12.0 + 0.13
		var at := center + Vector3(cos(angle), 0, sin(angle)) * CIRCLE_RADIUS
		var tall := 2.2 + 1.2 * absf(sin(k * 1.7))
		var basis := Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, 0.06 * sin(k * 2.3))
		d.block(d.opaque, at + Vector3(0, tall * 0.5 - 0.2, 0), Vector3(1.0, tall, 0.6), stone_color.lightened(0.05 * (k % 3)), basis)
		box(at + Vector3(0, tall * 0.5, 0), Vector3(1.0, tall, 0.6), null, -angle)
		if k % 4 == 1:
			# A lintel over every third pair.
			var next := center + Vector3(cos(angle + TAU / 12.0), 0, sin(angle + TAU / 12.0)) * CIRCLE_RADIUS
			d.block(d.opaque, (at + next) * 0.5 + Vector3(0, tall + 0.1, 0), Vector3(at.distance_to(next) + 0.8, 0.45, 0.7), stone_color,
					Basis(Vector3.UP, -(angle + TAU / 24.0) + PI * 0.5))
	d.attach(_visual, "CircleStones")
	_stone = Node3D.new()
	_stone.name = "MarkedStone"
	_content.add_child(_stone)
	_stone.position = center
	var marked: Detail = Detail.new(613)
	marked.block(marked.opaque, Vector3(0, 0.8, 0), Vector3(1.1, 1.6, 0.35), Color(0.3, 0.29, 0.3))
	marked.block(marked.glow, Vector3(0, 1.0, 0.18), Vector3(0.12, 0.6, 0.02), Color(0.55, 0.42, 0.95))
	marked.block(marked.glow, Vector3(0, 1.0, 0.18), Vector3(0.4, 0.1, 0.02), Color(0.55, 0.42, 0.95))
	marked.attach(_stone, "Stone")
	box(center + Vector3(0, 0.8, 0), Vector3(1.1, 1.6, 0.5), null)
	_apply_progress()


## The grave groups: headstones over low earth, each with a spot in front where a body rises.
func _graves() -> void:
	emergence = Emergence.new()
	emergence.name = "Emergence"
	_content.add_child(emergence)
	if not progress.has("graves_barrows"):
		progress["graves_barrows"] = {}
	emergence.setup(self, progress["graves_barrows"], 4101)
	emergence.cap = 7
	var d: Detail = Detail.new(614)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4102
	for id: StringName in GROUPS:
		var spec: Array = GROUPS[id]
		var center: Vector2 = spec[0]
		emergence.add_group(id, point(center.x, center.y) + Vector3(0, 0.5, 0), spec[1], Vector2i(2, 4) if id != &"circle" else Vector2i(2, 3))
		var count: int = spec[2]
		for k in count:
			var angle := TAU * k / count + rng.randf_range(-0.3, 0.3)
			var reach := rng.randf_range(3.0, 5.5)
			var x := center.x + cos(angle) * reach
			var z := center.y + sin(angle) * reach
			var at := point(x, z)
			var yaw := rng.randf_range(-0.3, 0.3)
			var stone := GRAVESTONE.instantiate() as Node3D
			_visual.add_child(stone)
			stone.position = at + Vector3(0, -0.05, 0)
			stone.rotation = Vector3(rng.randf_range(-0.12, 0.12), yaw, rng.randf_range(-0.15, 0.15))
			stone.scale = Vector3.ONE * rng.randf_range(1.6, 2.1)
			_weather_stone(stone)
			box(at + Vector3(0, 0.5, 0), Vector3(0.9, 1.0, 0.45), null, yaw)
			d.blob(d.opaque, at + Vector3(0, -0.1, 1.0).rotated(Vector3.UP, yaw), 0.7, Vector3(0.9, 0.35, 1.6), Color(0.2, 0.17, 0.13))
			if k == 0:
				var urn := URN.instantiate() as Node3D
				_visual.add_child(urn)
				urn.position = at + Vector3(0.7, -0.02, 0.3)
				urn.scale = Vector3.ONE * 1.8
				_weather_stone(urn)
			# The body rises in front of the stone, on the earth over the grave.
			var rise := at + Vector3(0, 0, 1.3).rotated(Vector3.UP, yaw)
			rise.y = height(rise.x, rise.z)
			var kinds: Array = spec[3]
			emergence.add_point("%s_%d" % [id, k], id, rise, yaw + PI, &"grave", kinds[k % kinds.size()], Color(0.3, 0.32, 0.27))
	d.attach(_visual, "GraveEarth")


## Kenney's bright stone, weathered to the project's: under the moon it glowed like bone.
func _weather_stone(root: Node) -> void:
	for view in root.find_children("*", "MeshInstance3D", true, false):
		(view as MeshInstance3D).material_override = stone()


## Rocks on the crest: short cover on the open ridge.
func _ridge_cover() -> void:
	var d: Detail = Detail.new(615)
	for z: float in [-30.0, -44.0, -58.0, -70.0, -84.0]:
		for side: float in [-1.0, 1.0]:
			if (int(z) / 2) % 2 == (1 if side > 0 else 0):
				continue
			var x := ridge_x(z) + side * 3.6
			var at := point(x, z)
			d.blob(d.opaque, at + Vector3(0, 0.3, 0), 0.9, Vector3(1.4, 0.9, 1.1), Color(0.26, 0.26, 0.25))
			box(at + Vector3(0, 0.55, 0), Vector3(1.9, 1.1, 1.4), null)
	d.attach(_visual, "RidgeRocks")


## A few dead trees and wind-bent oaks, off the paths.
func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4103
	var placed := 0
	var tries := 0
	while placed < 14 and tries < 200:
		tries += 1
		var x := rng.randf_range(-HALF_WIDTH + 6.0, HALF_WIDTH - 6.0)
		var z := rng.randf_range(-DEPTH + 8.0, -16.0)
		if absf(x - ridge_x(z)) < 4.0 or absf(x - hollow_x(z)) < 4.0 or Vector2(x, z).distance_to(CIRCLE) < CIRCLE_RADIUS + 4.0:
			continue
		var close := false
		for id: StringName in GROUPS:
			if (GROUPS[id][0] as Vector2).distance_to(Vector2(x, z)) < 8.0:
				close = true
		if close:
			continue
		var tree := MeshInstance3D.new()
		tree.mesh = Props.snag(200 + placed) if placed % 2 == 0 else Props.oak(200 + placed)
		tree.material_override = Props.vertex_material()
		_visual.add_child(tree)
		tree.position = point(x, z) - Vector3(0, 0.2, 0)
		tree.rotation.y = rng.randf() * TAU
		tree.scale = Vector3.ONE * rng.randf_range(0.8, 1.15)
		var trunk := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.35
		shape.height = 5.0
		trunk.shape = shape
		_geometry.add_child(trunk)
		trunk.position = point(x, z) + Vector3(0, 2.3, 0)
		placed += 1


# ---------------------------------------------------------------- the circle's stone

func _physics_process(_delta: float) -> void:
	if not active or not prepared or not is_instance_valid(player) or _prompt == null:
		return
	_prompt.visible = can_turn_stone()


## The stone can be turned once, close to it, when no foe near the circle is still fighting.
func can_turn_stone() -> bool:
	if progress.get("west_done", false) or _turning or not is_instance_valid(player):
		return false
	var center := to_global(point(CIRCLE.x, CIRCLE.y))
	if player.global_position.distance_to(center) > 2.6:
		return false
	for foe in enemies():
		if foe.is_engaged() and foe.global_position.distance_to(center) < 18.0:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if active and event.is_action_pressed(&"interact") and can_turn_stone():
		turn_stone()
		get_viewport().set_input_as_handled()


## The western event: the stone grinds round a quarter turn; far off a gate answers.
func turn_stone() -> void:
	if progress.get("west_done", false):
		return
	_turning = true
	progress["west_done"] = true
	var tween := create_tween()
	tween.tween_property(_stone, ^"rotation:y", PI * 0.5, 1.2).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_turning = false
		_apply_progress()
		story.emit("Far to the east, a gate answers"))
	var voice := AudioStreamPlayer3D.new()
	voice.stream = load("res://assets/audio/sfx/bell_echo.wav")
	voice.bus = &"SFX"
	voice.unit_size = 12.0
	_content.add_child(voice)
	voice.position = point(CIRCLE.x, CIRCLE.y) + Vector3(0, 1.5, 0)
	voice.play()


## What the story flags change here: the stone turned, the latched gate open.
func _apply_progress() -> void:
	var done: bool = progress.get("west_done", false)
	if is_instance_valid(_stone) and done and not _turning:
		_stone.rotation.y = PI * 0.5
	if is_instance_valid(_gate_body):
		_gate_body.disabled = done
	if is_instance_valid(_gate_panel):
		_gate_panel.rotation.y = -1.7 if done else 0.0


## A rest or a rise puts every grave back to sleep (the story stays as it is).
func reset_foes(paced: bool = false) -> void:
	if emergence != null and prepared:
		emergence.reset(false)
	await super(paced)
