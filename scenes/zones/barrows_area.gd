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
const CIRCLE_Y := 1.6
const CIRCLE_RADIUS := 9.5
const FENCE_Z := -9.0
## The tear the player walks through, and the latched gate for the way back.
const TEAR := Vector2(-3.5, 3.5)
const GATE := Vector2(19.5, 23.5)
const MOUNDS := [Vector4(25.0, -45.0, 5.0, 2.2), Vector4(26.0, -67.0, 4.5, 2.0), Vector4(4.0, -30.0, 4.0, 1.7),
		Vector4(32.0, -24.0, 3.5, 1.5), Vector4(-36.0, -62.0, 4.0, 1.6)]
## Grave groups: id -> [centre (x, z), radius it wakes within, graves, foe kinds].
const GROUPS := {
	&"hollow_a": [Vector2(13.0, -30.0), 11.0, 8, [&"husk", &"husk", &"ghoul", &"husk", &"spearman", &"husk", &"husk", &"ghoul"]],
	&"hollow_b": [Vector2(11.0, -52.0), 11.0, 8, [&"husk", &"shieldbearer", &"husk", &"husk", &"spearman", &"husk", &"ghoul", &"husk"]],
	&"hollow_c": [Vector2(17.0, -74.0), 11.0, 8, [&"husk", &"husk", &"husk", &"spearman", &"husk", &"ghoul", &"husk", &"shieldbearer"]],
	&"ridge": [Vector2(-28.0, -50.0), 10.0, 7, [&"husk", &"spearman", &"husk", &"husk", &"ghoul", &"husk", &"husk"]],
	&"circle": [Vector2(0.0, -98.0), 14.0, 6, [&"husk", &"husk", &"husk", &"spearman", &"husk", &"ghoul"]],
}
## How many of a group's graves open when it wakes (the circle's burst is smaller), and the
## most dead up at once on the downs.
const WAKE := Vector2i(5, 7)
const WAKE_CIRCLE := Vector2i(4, 6)
const RISEN_CAP := 11

## Kenney's Graveyard Kit (CC0): headstones in rows over the downs, iron borders, small crypts,
## the great crypt at the far end, and the fire baskets that burn violet as the dead stir.
const GY := "res://assets/environment/graveyard-kit/%s.glb"
const FireFx = preload("res://scenes/fx/fire_fx.gd")
const SoulStone = preload("res://scenes/zones/soul_stone.gd")
const KIT_SCALE := 2.0
const STONE_TINT := Color(0.34, 0.33, 0.33)
const DARK_TINT := Color(0.24, 0.22, 0.22)
const HEADSTONES := ["gravestone-bevel", "gravestone-round", "gravestone-roof", "gravestone-cross", "gravestone-cross-large",
		"gravestone-wide", "gravestone-decorative", "gravestone-broken", "cross", "cross-wood", "gravestone-round", "gravestone-bevel"]
## Kit footprints (x, y, z) for colliders, in kit units.
const FOOTPRINTS := {
	"gravestone-bevel": Vector3(0.45, 0.53, 0.25), "gravestone-round": Vector3(0.45, 0.58, 0.25), "gravestone-roof": Vector3(0.49, 0.61, 0.25),
	"gravestone-cross": Vector3(0.45, 0.91, 0.33), "gravestone-cross-large": Vector3(0.45, 0.94, 0.33), "gravestone-wide": Vector3(0.85, 0.57, 0.3),
	"gravestone-decorative": Vector3(0.51, 0.59, 0.25), "gravestone-broken": Vector3(0.51, 0.34, 0.39), "cross": Vector3(0.67, 1.05, 0.25),
	"cross-wood": Vector3(0.43, 1.04, 0.43), "pillar-obelisk": Vector3(0.35, 1.01, 0.35), "pillar-square": Vector3(0.35, 1.15, 0.35),
	"crypt-small": Vector3(1.35, 1.7, 1.4), "crypt-large": Vector3(1.85, 1.76, 2.4), "urn-round": Vector3(0.26, 0.38, 0.26),
}
## The great crypt beyond the circle, its door toward it.
const CRYPT := Vector2(0.0, -114.0)
const CRYPT_SCALE := 4.2

signal story(text: String)

var emergence: Emergence
var _noise := FastNoiseLite.new()
var _stone: Node3D
var _gate_body: CollisionShape3D
var _gate_panel: Node3D
var _prompt: Label3D
var _turning := false
var _soul: Node3D
## The graveyard's placements, made once (main thread) and read by the colliders and by the
## detail builders: [kit path, transform, collider size (zero: none), tint].
var _plan: Array = []
var _plots: Array[Vector2] = []
## Fire baskets: [ground point, group id or &""].
var _fire_spots: Array = []
var _fires: Array = []


func _init() -> void:
	zone_id = "barrows"
	weather_preset = &"barrows"
	title = "THE BARROW DOWNS"
	bounds = AABB(Vector3(-HALF_WIDTH - 1.0, -12.0, -DEPTH - 2.0), Vector3(HALF_WIDTH * 2.0 + 2.0, 40.0, DEPTH + 4.0))
	entry_local = Vector3(0, 0, -2.0)
	respawn_local = Vector3(0, 0, -2.0)
	# Close enough to be built while the player walks the side way, not while at the bonfire.
	load_distance = Vector2(70.0, 110.0)
	_noise.seed = 31
	_noise.frequency = 0.035
	# The ash hooker keeps the cross path between the ridge and the hollow.
	foes_spec = [[&"hooker", Vector3(-5.0, height(-5.0, -62.0) + 0.3, -62.0), 0.0, Color(0.3, 0.29, 0.32)]]


# ---------------------------------------------------------------- terrain

func height(x: float, z: float) -> float:
	var h := 0.5 * _noise.get_noise_2d(x, z)
	# The ridge: rising gently from the entrance yard to a 3 m crest, falling again to the circle.
	var ridge_top := 0.0
	if z < -8.0:
		ridge_top = 3.0 * smoothstep(-8.0, -40.0, z) * (1.0 - smoothstep(-80.0, -96.0, z)) + CIRCLE_Y * smoothstep(-80.0, -96.0, z)
	h += ridge_top * (1.0 - smoothstep(3.0, 20.0, absf(x - ridge_x(z))))
	# The hollow: a little over a metre down between the barrows.
	var hollow := smoothstep(-8.0, -22.0, z) * (1.0 - smoothstep(-80.0, -92.0, z))
	h -= 1.2 * hollow * (1.0 - smoothstep(4.0, 14.0, absf(x - hollow_x(z))))
	for mound: Vector4 in MOUNDS:
		var d := Vector2(x - mound.x, z - mound.y).length()
		if d < mound.z:
			h += mound.w * 0.55 * (0.5 + 0.5 * cos(PI * d / mound.z))
	# The circle stands on a level rise.
	var to_circle := Vector2(x, z).distance_to(CIRCLE)
	h = lerpf(h, CIRCLE_Y, 1.0 - smoothstep(CIRCLE_RADIUS + 2.5, CIRCLE_RADIUS + 7.0, to_circle))
	# Steep banks close the downs at the sides and the far end.
	var edge := minf(HALF_WIDTH - absf(x), DEPTH + z)
	h += 7.0 * (1.0 - smoothstep(0.0, 8.0, edge))
	# The great crypt stands on a level pad cut into the far bank.
	var pad := (1.0 - smoothstep(6.0, 9.0, absf(x - CRYPT.x))) * (1.0 - smoothstep(-106.0, -103.0, z))
	h = lerpf(h, CIRCLE_Y, pad)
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
		if j % 16 == 15:
			await pace()
	# Collision: one height map, a metre a sample, centred on the downs.
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = heights
	var holder := CollisionShape3D.new()
	holder.shape = shape
	_geometry.add_child(holder)
	holder.position = Vector3(0, 0, -1.0 - (depth - 1) * 0.5)
	await pace()
	# Visual: chunks of 15 m, so no mesh spans more lights than the renderer gives one object.
	var chunk := 15
	var ground := Props.vertex_material(0.84)
	var built_chunks := 0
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
			built_chunks += 1
			if built_chunks % 2 == 0:
				await pace()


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
	holder.add_child(Detail.fireflies(Vector3.ZERO, Vector3.ONE, 2))
	var d: Detail = Detail.new(3)
	var small := Transform3D(Basis.from_scale(Vector3.ONE * 0.1), Vector3.ZERO)
	for kind: String in ["gravestone-round", "grave", "iron-fence-border", "crypt-small", "fire-basket", "pillar-square"]:
		d.kit(GY % kind, small, STONE_TINT)
	d.attach(holder, "Kit")
	var fire := FireFx.new()
	fire.palette = &"violet"
	fire.lit = true
	holder.add_child(fire)


func _layout() -> void:
	await _terrain()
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
	_plan_graveyard()
	var made := 0
	for item: Array in _plan:
		var size: Vector3 = item[2]
		if size == Vector3.ZERO:
			continue
		var t: Transform3D = item[1]
		var yaw := t.basis.get_euler().y
		box(t.origin + Vector3(0, size.y * 0.5, 0), size, null, yaw)
		made += 1
		if made % 80 == 0:
			await pace()
	await pace()
	_ridge_cover()
	await pace()
	await _trees()
	await pace()
	lamp(Vector3(TEAR.y + 0.8, 2.3, FENCE_Z + 0.6), 8.5, 10.0, Color(1.0, 0.58, 0.24), &"lantern", "Lamp")
	lamp(Vector3(GATE.x - 0.8, 2.2, FENCE_Z + 0.6), 7.5, 9.0, Color(1.0, 0.54, 0.22), &"torch", "WatchFireGate")
	var circle_glow := cold_light(point(CIRCLE.x, CIRCLE.y) + Vector3(0, 2.2, 0), 5.5, 14.0, Color(0.72, 0.34, 1.0))
	circle_glow.omni_attenuation = 0.85
	loop_sound("res://assets/audio/ambience/rain.ogg", Vector3(0, 3.0, -50.0), -12.0, 20.0)


func _detail_nodes() -> void:
	await _light_fires()
	ambient(Detail.mist(Vector3(hollow_x(-50.0), -1.2, -50.0), Vector3(10.0, 0.4, 30.0), 18))
	ambient(Detail.mist(point(CIRCLE.x, CIRCLE.y) + Vector3(0, 0.5, 0), Vector3(9.0, 0.3, 9.0), 8))
	# Rare fireflies over the wet hollow and round the circle.
	for z: float in [-32.0, -58.0, -78.0]:
		ambient(Detail.fireflies(point(hollow_x(z), z) + Vector3(0, 1.0, 0), Vector3(5.0, 0.7, 7.0), 6))
	ambient(Detail.fireflies(point(CIRCLE.x, CIRCLE.y) + Vector3(0, 1.2, 0), Vector3(10.0, 0.8, 10.0), 8))
	_prompt = Label3D.new()
	_prompt.name = "StonePrompt"
	_prompt.text = "E / A   Забрать камень душ"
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
	_gate_body = movable(point((GATE.x + GATE.y) * 0.5, FENCE_Z) + Vector3(0, 1.2, 0), Vector3(GATE.y - GATE.x, 2.4, 0.2))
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
## centre a stele with the soul stone floating over it: a violet ring of light, turning slowly.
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
	_stone.name = "Stele"
	_content.add_child(_stone)
	_stone.position = center
	var stele: Detail = Detail.new(613)
	stele.block(stele.opaque, Vector3(0, 0.65, 0), Vector3(0.62, 1.3, 0.62), Color(0.3, 0.29, 0.3))
	stele.block(stele.opaque, Vector3(0, 1.36, 0), Vector3(0.82, 0.12, 0.82), Color(0.26, 0.25, 0.27))
	stele.block(stele.opaque, Vector3(0, 0.06, 0), Vector3(0.95, 0.12, 0.95), Color(0.24, 0.23, 0.25))
	stele.attach(_stone, "Stone")
	box(center + Vector3(0, 0.7, 0), Vector3(0.82, 1.4, 0.82), null)
	_soul = SoulStone.ring(0.42)
	_soul.name = "SoulStone"
	_stone.add_child(_soul)
	_soul.position = Vector3(0, 2.15, 0)
	_soul.visible = not progress.get("west_done", false)
	_apply_progress()


## The grave groups: headstones over low earth, each with a spot in front where a body rises.
func _graves() -> void:
	emergence = Emergence.new()
	emergence.name = "Emergence"
	_content.add_child(emergence)
	if not progress.has("graves_barrows"):
		progress["graves_barrows"] = {}
	emergence.setup(self, progress["graves_barrows"], 4101)
	emergence.cap = RISEN_CAP
	var d: Detail = Detail.new(614)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4102
	for id: StringName in GROUPS:
		var spec: Array = GROUPS[id]
		var center: Vector2 = spec[0]
		emergence.add_group(id, point(center.x, center.y) + Vector3(0, 0.5, 0), spec[1], WAKE if id != &"circle" else WAKE_CIRCLE)
		var count: int = spec[2]
		for k in count:
			var angle := TAU * k / count + rng.randf_range(-0.3, 0.3)
			var reach := rng.randf_range(3.0, 6.5)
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


# ---------------------------------------------------------------- the graveyard

## The whole graveyard, laid out once: plots of graves in rows on a grid over the downs (kept off
## both paths, the circle, the waking groups, the barrows and the banks), iron borders round some,
## small crypts, the fire baskets along the paths and round the waking graves, and the great crypt.
func _plan_graveyard() -> void:
	if not _plan.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301
	for gz in range(-17, -106, -9):
		for gx in range(-40, 41, 9):
			var c := Vector2(gx + rng.randf_range(-1.2, 1.2), gz + rng.randf_range(-1.2, 1.2))
			if not _plot_free(c) or rng.randf() < 0.1:
				continue
			_plots.append(c)
			if rng.randf() < 0.14:
				_crypt_plot(c, rng)
			else:
				_grave_plot(c, rng)
	# Fire baskets: along both paths every 15 m, sides alternating; round each waking group; round
	# the circle; either side of the great crypt's door.
	for path in 2:
		var side := 1.0
		for z in range(-20, -86, -15):
			var x: float = (ridge_x(z) if path == 0 else hollow_x(z)) + side * 3.3
			_fire_spots.append([point(x, z), _nearest_group(Vector2(x, z))])
			side = -side
	for id: StringName in GROUPS:
		var center: Vector2 = GROUPS[id][0]
		if id == &"circle":
			continue
		for k in 3:
			var angle := TAU * k / 3.0 + 0.5
			var at := center + Vector2(cos(angle), sin(angle)) * 7.0
			_fire_spots.append([point(at.x, at.y), id])
	for k in 4:
		var angle := TAU * k / 4.0 + PI * 0.25
		var at := CIRCLE + Vector2(cos(angle), sin(angle)) * (CIRCLE_RADIUS + 2.6)
		_fire_spots.append([point(at.x, at.y), &"circle"])
	for side: float in [-1.0, 1.0]:
		_fire_spots.append([point(CRYPT.x + side * 5.4, CRYPT.y + 6.2), &"circle"])
	for spot: Array in _fire_spots:
		var at: Vector3 = spot[0]
		_place("pillar-square", at, 0.0, 1.5, true)
		_place("fire-basket", at + Vector3(0, 1.15 * 1.5, 0), 0.0, 2.2, false, DARK_TINT)
	# The great crypt: its door toward the circle, iron borders running off either side.
	var base := point(CRYPT.x, CRYPT.y)
	_place("crypt-large", base, PI, CRYPT_SCALE, true)
	_place("crypt-large-roof", base + Vector3(0, 1.0 * CRYPT_SCALE, 0), PI, CRYPT_SCALE, false)
	_place("crypt-large-door", base + Vector3(0, 0, 1.2 * CRYPT_SCALE + 0.05), PI, CRYPT_SCALE, false, DARK_TINT)
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var at := point(CRYPT.x + side * (4.6 + k * 2.0), CRYPT.y + 3.0)
			_place("iron-fence-border" if k < 3 else "iron-fence-border-column", at, PI, KIT_SCALE, true, DARK_TINT)
		_place("lightpost-single", point(CRYPT.x + side * 3.0, CRYPT.y + 7.5), 0.0, 2.0, true, DARK_TINT)


func _nearest_group(at: Vector2) -> StringName:
	for id: StringName in GROUPS:
		if (GROUPS[id][0] as Vector2).distance_to(at) < 16.0:
			return id
	return &""


func _plot_free(c: Vector2) -> bool:
	if c.y > -15.0 or c.y < -DEPTH + 12.0 or absf(c.x) > HALF_WIDTH - 9.0:
		return false
	if absf(c.x - ridge_x(c.y)) < 7.0 or absf(c.x - hollow_x(c.y)) < 7.0:
		return false
	if c.distance_to(CIRCLE) < CIRCLE_RADIUS + 7.0 or (absf(c.x - CRYPT.x) < 11.0 and c.y < -100.0):
		return false
	for id: StringName in GROUPS:
		if (GROUPS[id][0] as Vector2).distance_to(c) < 9.0:
			return false
	for mound: Vector4 in MOUNDS:
		if Vector2(mound.x, mound.y).distance_to(c) < mound.z + 3.5:
			return false
	return true


## A plot of graves: up to three rows of four, headstones at the head, earth or a stone border
## over each grave; candles on a few; now and then an iron border round the plot.
func _grave_plot(c: Vector2, rng: RandomNumberGenerator) -> void:
	var turn := rng.randf_range(-0.25, 0.25)
	var basis := Basis(Vector3.UP, turn)
	for row in 3:
		for col in 4:
			if rng.randf() < 0.18:
				continue
			var local := Vector3((col - 1.5) * 2.1 + rng.randf_range(-0.15, 0.15), 0, (row - 1) * 3.0 - 1.0)
			var head := c + Vector2((basis * local).x, (basis * local).z)
			var yaw := turn + rng.randf_range(-0.12, 0.12)
			var kind: String = HEADSTONES[rng.randi() % HEADSTONES.size()]
			var lean := Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.08)) * Basis(Vector3.FORWARD, rng.randf_range(-0.08, 0.08))
			_place(kind, point(head.x, head.y) + Vector3(0, -0.04, 0), yaw, KIT_SCALE * rng.randf_range(0.95, 1.2), true, STONE_TINT, lean)
			var front := Vector3(0, 0, 1.4).rotated(Vector3.UP, yaw)
			var grave := point(head.x + front.x, head.y + front.z)
			var roll := rng.randf()
			if roll < 0.55:
				_place("grave", grave + Vector3(0, -0.03, 0), yaw, KIT_SCALE, false, Color(0.3, 0.26, 0.24))
			elif roll < 0.85:
				_place("grave-border", grave + Vector3(0, -0.02, 0), yaw, KIT_SCALE, false, STONE_TINT)
			elif roll < 0.9:
				_place("coffin-old", grave + Vector3(0, -0.02, 0), yaw, KIT_SCALE, false, DARK_TINT)
			var extra := rng.randf()
			if extra < 0.08:
				_place("candle-multiple", point(head.x, head.y) + front * 0.45, yaw, KIT_SCALE, false, STONE_TINT)
			elif extra < 0.14:
				_place("urn-round", point(head.x, head.y) + front * 0.4 + Vector3(0.5, 0, 0), yaw, KIT_SCALE, false, STONE_TINT)
			elif extra < 0.17:
				_place("shovel-dirt", grave + Vector3(0.9, 0, 0), yaw, KIT_SCALE, false, DARK_TINT)
	if rng.randf() < 0.35:
		# An iron border, open in the middle of the front.
		var half := Vector2(4.6, 5.0)
		for edge: Array in [[Vector3(-half.x, 0, -half.y), Vector3(1, 0, 0), half.x * 2.0], [Vector3(-half.x, 0, -half.y), Vector3(0, 0, 1), half.y * 2.0],
				[Vector3(half.x, 0, -half.y), Vector3(0, 0, 1), half.y * 2.0], [Vector3(-half.x, 0, half.y), Vector3(1, 0, 0), half.x * 2.0]]:
			var start: Vector3 = edge[0]
			var along: Vector3 = edge[1]
			var length: float = edge[2]
			var count := roundi(length / 2.0)
			for k in count:
				var u := length / count * (k + 0.5)
				if along.x != 0.0 and start.z > 0.0 and absf(u - length * 0.5) < 1.2:
					continue
				var local := start + along * u
				var at := c + Vector2((basis * local).x, (basis * local).z)
				var yaw := turn + (0.0 if along.x != 0.0 else PI * 0.5)
				_place("iron-fence-border" if rng.randf() < 0.8 else "iron-fence-damaged", point(at.x, at.y), yaw, KIT_SCALE * Vector3(length / count / 2.0, 1.0, 1.0).x, true, DARK_TINT)
	if rng.randf() < 0.25:
		_place("pillar-obelisk", point(c.x + 4.0, c.y + 4.4), rng.randf() * TAU, KIT_SCALE, true, STONE_TINT)


## A small crypt with its roof, a couple of headstones beside it.
func _crypt_plot(c: Vector2, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf_range(-0.2, 0.2)
	var at := point(c.x, c.y) + Vector3(0, -0.05, 0)
	_place("crypt-small", at, yaw, 2.8, true, STONE_TINT)
	_place("crypt-small-roof", at + Vector3(0, 1.0 * 2.8, 0), yaw, 2.8, false, DARK_TINT)
	for side: float in [-1.0, 1.0]:
		var stone := c + Vector2(side * 3.4, 1.6)
		_place(HEADSTONES[rng.randi() % HEADSTONES.size()], point(stone.x, stone.y), yaw + rng.randf_range(-0.2, 0.2), KIT_SCALE, true, STONE_TINT)


func _place(kind: String, at: Vector3, yaw: float, size: float, solid: bool, tint := STONE_TINT, extra := Basis.IDENTITY) -> void:
	var basis := (Basis(Vector3.UP, yaw) * extra).scaled(Vector3.ONE * size)
	var collider := Vector3.ZERO
	if solid:
		var foot: Vector3 = FOOTPRINTS.get(kind, Vector3(1.0, 0.88, 0.2) if kind.begins_with("iron") else Vector3(0.3, 0.8, 0.3))
		collider = foot * size
	_plan.append([GY % kind, Transform3D(basis, at), collider, tint])


func _detail_regions() -> Array:
	# Bands across the downs: no merged multimesh spans more fires than one object gets lights.
	var bands := [-30.0, -50.0, -70.0, -90.0, -200.0]
	var regions := []
	for i in bands.size():
		regions.append([Detail.new(640 + i), "Graveyard%d" % i])
	for item: Array in _plan:
		var z: float = (item[1] as Transform3D).origin.z
		for i in bands.size():
			if z > bands[i]:
				(regions[i][0] as Detail).kit(item[0], item[1], item[3])
				break
	return regions


## The violet fires: unlit until the hero comes near or the dead of their group stir.
func _light_fires() -> void:
	_fires.clear()
	for i in _fire_spots.size():
		var spot: Array = _fire_spots[i]
		var fire := FireFx.new()
		fire.name = "GraveFire%d" % _fires.size()
		fire.palette = &"violet"
		fire.size = 1.6
		fire.light_energy = 10.5
		fire.light_range = 13.5
		fire.lit = false
		_content.add_child(fire)
		fire.position = (spot[0] as Vector3) + Vector3(0, 1.15 * 1.5 + 0.2, 0)
		_fires.append([fire, spot[1]])
		if i % 4 == 3:
			await pace()
	if emergence != null:
		emergence.group_woken.connect(func(group: StringName) -> void:
			for entry: Array in _fires:
				if entry[1] == group:
					(entry[0] as Node).kindle())
	if progress.get("west_done", false):
		for entry: Array in _fires:
			(entry[0] as Node).kindle()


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
		for plot: Vector2 in _plots:
			if plot.distance_to(Vector2(x, z)) < 7.0:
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
		if placed % 3 == 0:
			await pace()


# ---------------------------------------------------------------- the circle's stone

func _physics_process(_delta: float) -> void:
	if not active or not prepared or not is_instance_valid(player) or _prompt == null:
		return
	_prompt.visible = can_take_stone()
	if is_instance_valid(_soul) and _soul.visible and not _turning:
		SoulStone.hover(_soul, Time.get_ticks_msec() / 1000.0, 2.15)
	var here := to_local(player.global_position)
	for entry: Array in _fires:
		var fire: Node3D = entry[0]
		if is_instance_valid(fire) and not fire.is_lit() and fire.position.distance_to(here) < 15.0:
			fire.kindle()


## The soul stone can be taken once, close to it, when no foe near the circle is still fighting.
func can_take_stone() -> bool:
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
	if active and event.is_action_pressed(&"interact") and can_take_stone():
		take_stone()
		get_viewport().set_input_as_handled()


## The western event: the hero takes the soul stone. The ring rises off the stele, shrinks and
## comes to him; the violet fires of the downs wake. He carries it (scenes/zones/soul_stone.gd)
## to the socket by the hamlet's gate.
func take_stone() -> void:
	if progress.get("west_done", false):
		return
	_turning = true
	progress["west_done"] = true
	var tween := create_tween()
	tween.tween_property(_soul, ^"position:y", 2.6, 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_soul, ^"global_position", player.global_position + Vector3.UP * 1.1, 0.45).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(_soul, ^"scale", Vector3.ONE * 0.15, 0.45)
	tween.tween_callback(func() -> void:
		_turning = false
		_soul.visible = false
		_soul.scale = Vector3.ONE
		_apply_progress()
		for entry: Array in _fires:
			(entry[0] as Node).kindle())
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
	if is_instance_valid(_soul) and not _turning:
		_soul.visible = not done
	if is_instance_valid(_gate_body):
		_gate_body.disabled = done
	if is_instance_valid(_gate_panel):
		_gate_panel.rotation.y = -1.7 if done else 0.0


## A rest or a rise puts every grave back to sleep (the story stays as it is).
func reset_foes(paced: bool = false) -> void:
	if emergence != null and prepared:
		emergence.reset(false)
	if not progress.get("west_done", false):
		for entry: Array in _fires:
			if is_instance_valid(entry[0]):
				(entry[0] as Node).snuff()
	await super(paced)
